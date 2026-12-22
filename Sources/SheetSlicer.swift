import AppKit
import CoreGraphics
import ImageIO

/// Turns a flat sprite sheet (e.g. a JPEG on a solid background) into individual
/// transparent frames.
///
/// Pipeline: load pixels -> detect background colour(s) from the border -> pull a soft
/// alpha matte off a coloured background (or keep the sheet's own alpha) -> clean that
/// alpha the way chibbi-desktop-cute's sprite extractor does (levels, dust, haze) ->
/// connected components -> drop text labels -> per frame, keep only the pieces that
/// belong to it. Black backgrounds still use the older flood-fill and feather.
final class SheetSlicer {
    struct Item {
        var rect: CGRect          // pixel rect, top-left origin
        var components: Set<Int32>
        var isMajor: Bool
        var mainComponent: Int32
    }

    struct Component {
        var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
        var count = 0
        var sumX = 0
        var magenta = 0
        var w: Int { maxX - minX + 1 }
        var h: Int { maxY - minY + 1 }
    }

    let width: Int
    let height: Int
    /// The image as loaded, untouched.
    let source: CGImage
    /// True when the sheet already had real transparency.
    private(set) var hadAlpha = false
    /// True when `rgba` holds clean premultiplied colour (real alpha, or the soft matte).
    private(set) var premultiplied = false
    /// True when the keyed-out background is dark: colours along soft edges are then
    /// already "premultiplied against black" and must not be darkened again.
    private(set) var darkBackground = false
    /// Main background colour (for un-mixing soft edge pixels on coloured backgrounds).
    private(set) var bgColor: (Float, Float, Float) = (0, 0, 0)
    /// Premultiplied RGBA, row 0 = top of the image.
    private(set) var rgba: [UInt8]
    private(set) var alpha: [UInt8]
    private(set) var labels: [Int32]
    private(set) var components: [Component] = []
    private(set) var items: [Item] = []
    private(set) var labelComponents: Set<Int32> = []
    /// Pixels inside these rects are left out of the next crops (set per section, for frames that overlap).
    var erase: [CGPath] = []
    @inline(__always) private func erased(_ x: Int, _ y: Int) -> Bool {
        if erase.isEmpty { return false }
        let pt = CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5)
        return erase.contains { $0.contains(pt) }
    }
    private(set) var labelRects: [CGRect] = []
    /// Colour distance from the background, per pixel (255 when the image had real alpha).
    private(set) var bgDistance: [Float] = []

    init?(url: URL, tolerance: Double = 16, exclude: [CGRect] = [], strongThreshold: Float = 48) {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        source = img
        width = img.width
        height = img.height
        rgba = [UInt8](repeating: 0, count: width * height * 4)
        let w = width, h = height
        let ok: Bool = rgba.withUnsafeMutableBytes { ptr in
            guard let ctx = CGContext(data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        alpha = [UInt8](repeating: 255, count: w * h)
        labels = [Int32](repeating: -1, count: w * h)
        let originalPixels = rgba
        removeBackground(tolerance: tolerance)
        labelRects = hadAlpha ? [] : findLabelRects(in: originalPixels)
        eraseCaptions(in: originalPixels)
        for r in exclude {
            let c = r.integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
            if c.isEmpty { continue }
            for y in Int(c.minY)..<Int(c.maxY) { for x in Int(c.minX)..<Int(c.maxX) { alpha[y * width + x] = 0 } }
        }
        findComponents(strong: strongThreshold)
        classify()
    }

    // MARK: Background removal

    private func captionInk(_ pixels: [UInt8], _ p: Int) -> Bool {
        let i = p * 4
        let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
        return (darkBackground && r > 100 && b > 60 && g < r - 45 && g < b - 10)
            || (b >= 80 && r < 50 && g < 16 && b - r > 55)
    }

    /// Follow each pill's silhouette, including its white text and anti-aliased rim.
    /// A bounding rectangle also erases hair in the pill's rounded corners and under
    /// uneven bottom edges, even when that hair is visibly separate in the source.
    private func eraseCaptions(in pixels: [UInt8]) {
        guard !labelRects.isEmpty else { return }
        var mask = [Bool](repeating: false, count: width * height)
        for rect in labelRects {
            let r = rect.integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
            guard !r.isEmpty else { continue }
            let rows = Array(Int(r.minY)..<Int(r.maxY))
            let counts = rows.map { y in
                (Int(r.minX)..<Int(r.maxX)).reduce(0) { $0 + (captionInk(pixels, y * width + $1) ? 1 : 0) }
            }
            // A few purple outline pixels below a title may also satisfy the navy
            // colour test. They are not part of the broad, filled caption pill.
            let minimumRow = darkBackground ? 1 : max(4, (counts.max() ?? 0) / 4)
            let bodyRows = rows.indices.filter { counts[$0] >= minimumRow }
            guard let first = bodyRows.first, let last = bodyRows.last else { continue }
            for x in Int(r.minX)..<Int(r.maxX) {
                var top = height, bottom = -1
                for y in rows[first]...rows[last] where captionInk(pixels, y * width + x) {
                    top = min(top, y); bottom = max(bottom, y)
                }
                if bottom >= top { for y in top...bottom { mask[y * width + x] = true } }
            }
        }
        let lightRim = morph(mask, radius: 4, erode: false)
        mask = morph(mask, radius: 2, erode: false)
        for p in mask.indices {
            let i = p * 4
            let white = min(pixels[i], pixels[i + 1], pixels[i + 2]) > 180
            if mask[p] || (lightRim[p] && white) { alpha[p] = 0 }
        }
    }

    private func borderPalette() -> [(Double, Double, Double)]? {
        var buckets: [Int: (n: Int, r: Int, g: Int, b: Int)] = [:]
        var total = 0, transparent = 0
        func sample(_ x: Int, _ y: Int) {
            let i = (y * width + x) * 4
            total += 1
            if rgba[i + 3] < 16 { transparent += 1; return }
            let key = (Int(rgba[i]) >> 5) << 6 | (Int(rgba[i + 1]) >> 5) << 3 | (Int(rgba[i + 2]) >> 5)
            var e = buckets[key] ?? (0, 0, 0, 0)
            e.n += 1; e.r += Int(rgba[i]); e.g += Int(rgba[i + 1]); e.b += Int(rgba[i + 2])
            buckets[key] = e
        }
        for x in 0..<width { sample(x, 0); sample(x, 1); sample(x, height - 1); sample(x, height - 2) }
        for y in 0..<height { sample(0, y); sample(1, y); sample(width - 1, y); sample(width - 2, y) }
        if transparent > total / 2 { return nil } // already has real transparency
        let opaque = max(1, total - transparent)
        return buckets.values
            .filter { Double($0.n) / Double(opaque) > 0.05 }
            .sorted { $0.n > $1.n }
            .prefix(3)
            .map { (Double($0.r) / Double($0.n), Double($0.g) / Double($0.n), Double($0.b) / Double($0.n)) }
    }

    private func removeBackground(tolerance tol: Double) {
        let n = width * height
        guard let palette = borderPalette(), !palette.isEmpty else {
            // Authored transparency is already a matte. Re-keying or applying alpha levels
            // again erodes fine hair and makes semi-transparent details disappear.
            for p in 0..<n {
                alpha[p] = rgba[p * 4 + 3]
            }
            bgDistance = [Float](repeating: 255, count: n)
            hadAlpha = true
            premultiplied = true
            return
        }
        darkBackground = palette.allSatisfy { 0.299 * $0.0 + 0.587 * $0.1 + 0.114 * $0.2 < 40 }
        bgColor = (Float(palette[0].0), Float(palette[0].1), Float(palette[0].2))
        if !darkBackground {
            let (a, colour) = softMatte(tolerance: Float(tol))
            finishMatte(alpha: a, colour: colour)
            return
        }
        var dist = [Float](repeating: 0, count: n)
        for p in 0..<n {
            let i = p * 4
            let r = Float(rgba[i]), g = Float(rgba[i + 1]), b = Float(rgba[i + 2])
            var best = Float.greatestFiniteMagnitude
            for c in palette {
                let dr = r - Float(c.0), dg = g - Float(c.1), db = b - Float(c.2)
                best = min(best, dr * dr + dg * dg + db * db)
            }
            dist[p] = best.squareRoot()
        }
        bgDistance = dist
        let ftol = Float(tol)
        // 1. Flood-fill background-coloured pixels reachable from the image border.
        var isBG = [Bool](repeating: false, count: n)
        var stack: [Int] = []
        stack.reserveCapacity(width * 8)
        func seed(_ p: Int) { if !isBG[p] && dist[p] < ftol { isBG[p] = true; stack.append(p) } }
        for x in 0..<width { seed(x); seed((height - 1) * width + x) }
        for y in 0..<height { seed(y * width); seed(y * width + width - 1) }
        while let p = stack.popLast() {
            let x = p % width, y = p / width
            if x > 0 { seed(p - 1) }
            if x < width - 1 { seed(p + 1) }
            if y > 0 { seed(p - width) }
            if y < height - 1 { seed(p + width) }
        }
        // 2. Morphological opening of the background: thin dark tendrils (line art the fill
        //    crept along) are given back to the sprite.
        let radius = 2
        let eroded = morph(isBG, radius: radius, erode: true)
        isBG = morph(eroded, radius: radius, erode: false)
        // 2b. Enclosed pockets of pure background colour (e.g. the gap between a sparkle and
        //     the hair, fully ringed by glow). Only solid blocks count, so scattered dark
        //     pixels inside a bow or line art are left alone.
        var dark = [Bool](repeating: false, count: n)
        for p in 0..<n where !isBG[p] && dist[p] < ftol * 0.75 { dark[p] = true }
        dark = morph(morph(dark, radius: 2, erode: true), radius: 2, erode: false)
        var seen = [Bool](repeating: false, count: n)
        var pocket: [Int] = []
        for start in 0..<n where dark[start] && !seen[start] {
            pocket.removeAll(keepingCapacity: true)
            seen[start] = true
            stack.append(start)
            while let p = stack.popLast() {
                pocket.append(p)
                let x = p % width, y = p / width
                for q in [x > 0 ? p - 1 : -1, x < width - 1 ? p + 1 : -1, y > 0 ? p - width : -1, y < height - 1 ? p + width : -1]
                where q >= 0 && dark[q] && !seen[q] { seen[q] = true; stack.append(q) }
            }
            if pocket.count >= 60 {
                for p in pocket { isBG[p] = true }
                // Grow one ring into still-dark neighbours so the pocket's rim goes too.
                for p in pocket {
                    let x = p % width, y = p / width
                    for q in [x > 0 ? p - 1 : -1, x < width - 1 ? p + 1 : -1, y > 0 ? p - width : -1, y < height - 1 ? p + width : -1]
                    where q >= 0 && !isBG[q] && dist[q] < ftol { isBG[q] = true }
                }
            }
        }
        for p in 0..<n where isBG[p] { alpha[p] = 0 }
        // 3. Feather the edge: pixels touching the background that are still close to it in colour.
        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                let p = y * width + x
                if isBG[p] { continue }
                if isBG[p - 1] || isBG[p + 1] || isBG[p - width] || isBG[p + width] {
                    let d = dist[p]
                    if d < ftol * 2.5 {
                        let a = max(0, min(1, (d - ftol * 0.5) / (ftol * 2)))
                        alpha[p] = UInt8(a * 255)
                    }
                }
            }
        }
    }

    /// A soft alpha matte against a flat coloured background (the purple sheets).
    ///
    /// Each pixel the background can reach gets the smallest alpha that explains its colour as
    /// some foreground colour laid over the background ("colour to alpha"), and keeps that
    /// foreground colour, so edges carry no purple fringe and glows painted over the purple come
    /// out see-through instead of as purple blobs. The background reaches every background-like
    /// region that touches the sheet's border. Enclosed gaps need a contiguous patch of
    /// near-exact background, not just a count of vaguely similar pixels: lavender hair
    /// shading can otherwise be mistaken for a hole. Only the outermost pixel is feathered.
    private func softMatte(tolerance tol: Float) -> (alpha: [Float], colour: [Float]) {
        let n = width * height
        let B = [bgColor.0, bgColor.1, bgColor.2]
        let dead: Float = 6                          // per-channel noise: ±3 plus JPEG ringing
        let tolerance = max(1, tol)
        let gate0 = tolerance * 0.45, gate1 = tolerance * 1.2
        // The old 2× tolerance flood could pass through shaded edges and eat into hair.
        let softLimit = max(12, min(tolerance, 48))
        let plainLimit = min(16, tolerance * 0.4)
        var dist = [Float](repeating: 0, count: n)
        var c2a = [Float](repeating: 0, count: n)
        for p in 0..<n {
            var d2: Float = 0
            var tmax = Float.infinity
            for k in 0..<3 {
                let x = Float(rgba[p * 4 + k]) - B[k]
                d2 += x * x
                // The dead zone keeps a channel that sits near 0 or 255 (blue is ~251 here) from
                // turning a 2-level wobble into 50% alpha.
                let ax = abs(x) - dead
                guard ax > 0 else { continue }
                tmax = min(tmax, x > 0 ? (255 - B[k]) / ax : B[k] / ax)
            }
            let d = d2.squareRoot()
            dist[p] = d
            guard tmax.isFinite else { continue }
            let g = max(0, min(1, (d - gate0) / (gate1 - gate0)))
            c2a[p] = min(1, 1 / max(tmax, 1)) * g * g * (3 - 2 * g)
        }
        bgDistance = dist
        // Background-like regions (4-connected), and which of them belong to the background.
        var region = [Bool](repeating: false, count: n)
        var reach = [Bool](repeating: false, count: n)
        var stack: [Int] = []
        var members: [Int] = []
        for start in 0..<n where !region[start] && dist[start] < softLimit {
            members.removeAll(keepingCapacity: true)
            var touchesBorder = false, plain = 0, hasPlainPatch = false
            region[start] = true
            stack.append(start)
            while let p = stack.popLast() {
                members.append(p)
                let x = p % width, y = p / width
                if x == 0 || y == 0 || x == width - 1 || y == height - 1 { touchesBorder = true }
                if dist[p] < plainLimit {
                    plain += 1
                    if !hasPlainPatch && x > 0 && y > 0 && x < width - 1 && y < height - 1 {
                        hasPlainPatch = (-1...1).allSatisfy { dy in
                            (-1...1).allSatisfy { dx in dist[p + dy * width + dx] < plainLimit }
                        }
                    }
                }
                if x > 0, !region[p - 1], dist[p - 1] < softLimit { region[p - 1] = true; stack.append(p - 1) }
                if x < width - 1, !region[p + 1], dist[p + 1] < softLimit { region[p + 1] = true; stack.append(p + 1) }
                if y > 0, !region[p - width], dist[p - width] < softLimit { region[p - width] = true; stack.append(p - width) }
                if y < height - 1, !region[p + width], dist[p + width] < softLimit { region[p + width] = true; stack.append(p + width) }
            }
            let backgroundPocket = hasPlainPatch && plain >= 9
            if touchesBorder || backgroundPocket { for p in members { reach[p] = true } }
        }
        var alphaF = [Float](repeating: 1, count: n)
        var colour = [Float](repeating: 0, count: n * 3)
        for p in 0..<n {
            let x = p % width, y = p / width
            // Reached pixels, and the one-pixel band just inside them (the outermost ink).
            let soft = reach[p] || (x > 0 && reach[p - 1]) || (x < width - 1 && reach[p + 1])
                || (y > 0 && reach[p - width]) || (y < height - 1 && reach[p + width])
            let isInk = max(rgba[p * 4], rgba[p * 4 + 1], rgba[p * 4 + 2]) < 60
            let a: Float = soft && !isInk ? c2a[p] : 1
            alphaF[p] = a
            guard a > 0.001 else { continue }
            for k in 0..<3 {
                let c = Float(rgba[p * 4 + k])
                colour[p * 3 + k] = max(0, min(255, B[k] + (c - B[k]) / a))
            }
        }
        return (alphaF, colour)
    }

    /// chibbi-desktop-cute's alpha clean-up (tools/extract/extract.py, `load`): a levels pass
    /// (below 28 is haze, above 232 is solid), solid specks under 12 px are dust, and haze that
    /// isn't within 2 px of something solid goes. The colour is then stored premultiplied.
    private func finishMatte(alpha raw: [Float], colour: [Float]) {
        let n = width * height
        let lo: Float = 28, hi: Float = 232, speck = 12
        let a = raw.map { max(0, min(1, ($0 * 255 - lo) / (hi - lo))) }
        // Solid pieces (8-connected) and their sizes.
        var piece = [Int32](repeating: -1, count: n)
        var sizes: [Int] = []
        var stack: [Int] = []
        for start in 0..<n where piece[start] < 0 && a[start] > 0.5 {
            let id = Int32(sizes.count)
            var count = 0
            piece[start] = id
            stack.append(start)
            while let p = stack.popLast() {
                count += 1
                let x = p % width, y = p / width
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < width, ny < height else { continue }
                        let q = ny * width + nx
                        if piece[q] < 0 && a[q] > 0.5 { piece[q] = id; stack.append(q) }
                    }
                }
            }
            sizes.append(count)
        }
        // Everything within 2 px (a diamond) of a solid piece that isn't dust.
        var near = [Bool](repeating: false, count: n)
        for p in 0..<n where piece[p] >= 0 && sizes[Int(piece[p])] >= speck {
            let x = p % width, y = p / width
            for dy in -2...2 {
                for dx in -2...2 where abs(dx) + abs(dy) <= 2 {
                    let nx = x + dx, ny = y + dy
                    if nx >= 0, ny >= 0, nx < width, ny < height { near[ny * width + nx] = true }
                }
            }
        }
        for p in 0..<n {
            let v = near[p] ? a[p] : 0
            let a8 = UInt8((v * 255).rounded())
            alpha[p] = a8
            let i = p * 4
            for k in 0..<3 { rgba[i + k] = UInt8(min(Float(a8), (colour[p * 3 + k] * v).rounded())) }
            rgba[i + 3] = a8
        }
        premultiplied = true
    }

    /// Finds caption pills (wide, short boxes with a magenta border, or filled navy ones) so
    /// their text never ends up inside a frame.
    private func findLabelRects(in pixels: [UInt8]) -> [CGRect] {
        let n = width * height
        var mag = [Bool](repeating: false, count: n)
        var navy = [Bool](repeating: false, count: n)
        for p in 0..<n {
            let i = p * 4
            let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
            if r > 100 && b > 60 && g < r - 45 && g < b - 10 && darkBackground { mag[p] = true }
            if b >= 80 && r < 50 && g < 16 && b - r > 55 { navy[p] = true; mag[p] = true }   // navy pill fill
        }
        let ink = mag
        mag = morph(mag, radius: 3, erode: false)
        var seen = [Bool](repeating: false, count: n)
        var stack: [Int] = []
        var rects: [CGRect] = []
        for start in 0..<n where mag[start] && !seen[start] {
            var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
            var navyCount = 0
            seen[start] = true
            stack.append(start)
            while let p = stack.popLast() {
                let x = p % width, y = p / width
                if navy[p] { navyCount += 1 }
                // Dilation joins the label's ink for detection; it must not enlarge the
                // erased rectangle into the character immediately underneath the caption.
                if ink[p] {
                    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                }
                for q in [x > 0 ? p - 1 : -1, x < width - 1 ? p + 1 : -1, y > 0 ? p - width : -1, y < height - 1 ? p + width : -1]
                where q >= 0 && mag[q] && !seen[q] { seen[q] = true; stack.append(q) }
            }
            let w = maxX - minX + 1, h = maxY - minY + 1
            // Navy pills must be mostly navy fill (scattered dark-blue shading in a dress isn't a label).
            let filled = navyCount == 0 || Double(navyCount) >= 0.3 * Double(w * h)
            if filled && w >= 44 && h >= 12 && h <= 52 && Double(w) >= 2.2 * Double(h) {
                // Pad past the pill's light rim.
                let pad = darkBackground ? 1 : 2
                rects.append(CGRect(x: minX - pad, y: minY - pad, width: w + 2 * pad, height: h + 2 * pad))
            }
        }
        return rects
    }

    /// Separable square erosion/dilation of a boolean mask.
    private func morph(_ m: [Bool], radius r: Int, erode: Bool) -> [Bool] {
        var tmp = m, out = m
        for y in 0..<height {
            let row = y * width
            for x in 0..<width {
                var v = erode
                for dx in -r...r {
                    let nx = min(max(x + dx, 0), width - 1)
                    if erode ? !m[row + nx] : m[row + nx] { v = !erode; break }
                }
                tmp[row + x] = v
            }
        }
        for y in 0..<height {
            for x in 0..<width {
                var v = erode
                for dy in -r...r {
                    let ny = min(max(y + dy, 0), height - 1)
                    if erode ? !tmp[ny * width + x] : tmp[ny * width + x] { v = !erode; break }
                }
                out[y * width + x] = v
            }
        }
        return out
    }

    // MARK: Components

    /// Labels blobs using only clearly visible pixels, so the soft dark glow around
    /// everything can't glue a floating icon to the character. Glow pixels are then
    /// handed to the nearest blob, so dropping an icon drops its glow too.
    private func findComponents(strong: Float) {
        var stack: [Int] = []
        let threshold: UInt8 = 40
        let n = width * height
        @inline(__always) func isStrong(_ p: Int) -> Bool { alpha[p] > threshold && bgDistance[p] >= strong }
        for start in 0..<n where isStrong(start) && labels[start] < 0 {
            let id = Int32(components.count)
            var c = Component()
            labels[start] = id
            stack.append(start)
            while let p = stack.popLast() {
                let x = p % width, y = p / width
                c.count += 1
                c.sumX += x
                if x < c.minX { c.minX = x }; if x > c.maxX { c.maxX = x }
                if y < c.minY { c.minY = y }; if y > c.maxY { c.maxY = y }
                let i = p * 4
                let r = Int(rgba[i]), g = Int(rgba[i + 1]), b = Int(rgba[i + 2])
                if r > 110 && b > 70 && g < r - 50 && g < b - 15 { c.magenta += 1 }
                for dy in -1...1 {
                    let ny = y + dy
                    if ny < 0 || ny >= height { continue }
                    for dx in -1...1 {
                        let nx = x + dx
                        if nx < 0 || nx >= width || (dx == 0 && dy == 0) { continue }
                        let q = ny * width + nx
                        if labels[q] < 0 && isStrong(q) {
                            labels[q] = id
                            stack.append(q)
                        }
                    }
                }
            }
            components.append(c)
        }
        // Breadth-first spread of labels into the remaining (glow / dark) foreground pixels.
        var queue: [Int] = []
        queue.reserveCapacity(n / 4)
        for p in 0..<n where labels[p] >= 0 { queue.append(p) }
        var head = 0
        while head < queue.count {
            let p = queue[head]; head += 1
            let x = p % width, y = p / width
            let l = labels[p]
            for q in [x > 0 ? p - 1 : -1, x < width - 1 ? p + 1 : -1, y > 0 ? p - width : -1, y < height - 1 ? p + width : -1]
            where q >= 0 && labels[q] < 0 && alpha[q] > 0 {
                labels[q] = l
                queue.append(q)
            }
        }
    }

    private func classify() {
        var majors: [Int32] = []
        var minors: [Int32] = []
        for (i, c) in components.enumerated() {
            let id = Int32(i)
            if c.count < 12 { continue } // JPEG speckle
            let isLabel = c.h >= 14 && c.h <= 48 && c.w >= 60 && Double(c.w) >= 2.6 * Double(c.h)
                && Double(c.magenta) >= 0.04 * Double(c.count)
            if isLabel { labelComponents.insert(id); continue }
            if c.h >= 55 || c.count >= 3000 { majors.append(id) } else { minors.append(id) }
        }
        func rect(_ c: Component) -> CGRect {
            CGRect(x: c.minX, y: c.minY, width: c.w, height: c.h)
        }
        items = majors.map { id in
            Item(rect: rect(components[Int(id)]), components: [id], isMajor: true, mainComponent: id)
        }
        for id in minors {
            let r = rect(components[Int(id)])
            var best = -1
            var bestGap = CGFloat.greatestFiniteMagnitude
            for (k, item) in items.enumerated() where item.isMajor {
                let m = rect(components[Int(item.mainComponent)])
                let gx = max(0, max(m.minX - r.maxX, r.minX - m.maxX))
                let gy = max(0, max(m.minY - r.maxY, r.minY - m.maxY))
                let gap = (gx * gx + gy * gy).squareRoot()
                if gap < bestGap { bestGap = gap; best = k }
            }
            if best >= 0 && bestGap <= 26 {
                items[best].components.insert(id)
                items[best].rect = items[best].rect.union(r)
            } else {
                items.append(Item(rect: r, components: [id], isMajor: false, mainComponent: id))
            }
        }
        items.sort { a, b in
            if abs(a.rect.midY - b.rect.midY) > 60 { return a.rect.midY < b.rect.midY }
            return a.rect.minX < b.rect.minX
        }
    }

    // MARK: Section slicing

    struct Slice {
        var rect: CGRect      // tight pixel rect in the sheet, top-left origin
        var image: CGImage
        var mask: [UInt8]     // alpha, row 0 = top, rect-sized
        var anchorX: CGFloat  // horizontal centre of mass, pixels from rect.minX
    }

    @inline(__always) private func isForeground(_ p: Int) -> Bool {
        guard alpha[p] > 40 else { return false }
        let l = labels[p]
        return l < 0 || !labelComponents.contains(l)
    }

    /// Splits `region` into `count` frames by cutting at the emptiest columns.
    /// Works even when neighbouring sprites touch, because it only needs a valley
    /// in the column histogram rather than a clean gap.
    func slices(region: CGRect, count: Int) -> [Slice] {
        let r = region.integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !r.isEmpty, count > 0 else { return [] }
        let x0 = Int(r.minX), y0 = Int(r.minY), y1 = Int(r.maxY), W = Int(r.width)
        var proj = [Float](repeating: 0, count: W)
        for x in 0..<W {
            var c: Float = 0
            for y in y0..<y1 where isForeground(y * width + x0 + x) { c += 1 }
            proj[x] = c
        }
        var cuts: [Int] = []
        if count > 1 {
            // Smoothed column cost, with a bonus for being deep inside an empty gap.
            var cost = [Float](repeating: 0, count: W)
            var distToInk = [Float](repeating: 1e9, count: W)
            var last = -100000
            for x in 0..<W { if proj[x] > 0 { last = x }; distToInk[x] = Float(x - last) }
            last = 100000
            for x in stride(from: W - 1, through: 0, by: -1) {
                if proj[x] > 0 { last = x }
                distToInk[x] = min(distToInk[x], Float(last - x))
            }
            for x in 0..<W {
                var s: Float = 0
                for dx in -3...3 { s += proj[min(max(x + dx, 0), W - 1)] }
                cost[x] = s / 7 - min(distToInk[x], 40) * 0.05
            }
            let K = count - 1
            let minW = max(8, Int(Double(W) / Double(count) * 0.45))
            let inf = Float.greatestFiniteMagnitude / 4
            var dp = [[Float]](repeating: [Float](repeating: inf, count: W), count: K)
            var from = [[Int]](repeating: [Int](repeating: -1, count: W), count: K)
            for x in minW..<W { dp[0][x] = cost[x] }
            if K > 1 {
                for k in 1..<K {
                    var bestV = inf, bestX = -1
                    for x in 0..<W {
                        let xp = x - minW
                        if xp >= 0 && dp[k - 1][xp] < bestV { bestV = dp[k - 1][xp]; bestX = xp }
                        if bestX >= 0 { dp[k][x] = cost[x] + bestV; from[k][x] = bestX }
                    }
                }
            }
            var bestEnd = -1
            var bestV = inf
            for x in 0..<W where W - x >= minW && dp[K - 1][x] < bestV { bestV = dp[K - 1][x]; bestEnd = x }
            if bestEnd < 0 { return [] }
            var x = bestEnd
            for k in stride(from: K - 1, through: 0, by: -1) {
                cuts.append(x)
                x = from[k][x]
            }
            cuts.reverse()
        }
        // Small floating icons (sparkles, "?" marks) that a cut runs through belong to no
        // frame cleanly, so leave them out rather than ship half an icon. Specks go too.
        var drop = Set<Int32>()
        let local = components.enumerated().filter { $0.element.minX < x0 + W && $0.element.maxX >= x0 && $0.element.minY < y1 && $0.element.maxY >= y0 }
        let bodies = local.filter { $0.element.count >= 2500 }.map {
            CGRect(x: $0.element.minX, y: $0.element.minY, width: $0.element.w, height: $0.element.h).insetBy(dx: -4, dy: -4)
        }
        for (i, c) in local {
            let box = CGRect(x: c.minX, y: c.minY, width: c.w, height: c.h)
            if c.count < 40 && !bodies.contains(where: { $0.intersects(box) }) { drop.insert(Int32(i)); continue }
            let isIcon = c.count < 2500 && c.h < 62 && c.w < 75
            if isIcon && cuts.contains(where: { x0 + $0 > c.minX && x0 + $0 < c.maxX }) { drop.insert(Int32(i)) }
        }
        let bounds = [0] + cuts + [W]
        var out: [Slice] = []
        for i in 0..<(bounds.count - 1) {
            let seg = CGRect(x: x0 + bounds[i], y: y0, width: bounds[i + 1] - bounds[i], height: y1 - y0)
            if let s = slice(rect: seg, drop: drop) { out.append(s) }
        }
        return out
    }

    /// All foreground (non-label) pixels inside `rect` that belong to the frame (see
    /// `ownPieces`), trimmed to their bounding box. `effect` is for particle icons.
    func slice(rect: CGRect, drop: Set<Int32> = [], effect: Bool = false, trim: Bool = true) -> Slice? {
        let r = rect.integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !r.isEmpty else { return nil }
        // A deliberately authored, padded RGBA cell needs no ownership or colour-key
        // heuristics. Preserve every hair tip, prop and anti-aliased pixel as supplied.
        if hadAlpha && !trim {
            guard let (img, mask) = image(rect: r, components: nil, drop: drop),
                  mask.contains(where: { $0 > 40 }) else { return nil }
            return Slice(rect: r, image: img, mask: mask, anchorX: r.width / 2)
        }
        let rx0 = Int(r.minX), ry0 = Int(r.minY), rw = Int(r.width)
        let owned = ownPieces(in: r, effect: effect) { x, y in
            let p = y * self.width + x
            return self.isForeground(p) && !drop.contains(self.labels[p]) && !self.erased(x, y)
        }
        let own: (Int, Int) -> Bool = { x, y in owned[(y - ry0) * rw + (x - rx0)] }
        var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
        for y in Int(r.minY)..<Int(r.maxY) {
            for x in Int(r.minX)..<Int(r.maxX) where isForeground(y * width + x) && !drop.contains(labels[y * width + x]) && !erased(x, y) && own(x, y) {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard minX <= maxX else { return nil }
        // Pad by 2px so the feathered edge survives the trim, but stay inside the requested rect.
        let tight = trim
            ? CGRect(x: minX - 2, y: minY - 2, width: maxX - minX + 5, height: maxY - minY + 5).intersection(r)
            : r
        guard let (img, mask) = image(rect: tight, components: nil, drop: drop, own: own) else { return nil }
        let w = Int(tight.width)
        var sum: Double = 0, total: Double = 0
        for (i, a) in mask.enumerated() where a > 40 { sum += Double(i % w); total += 1 }
        return Slice(rect: tight, image: img, mask: mask, anchorX: CGFloat(total > 0 ? sum / total : Double(w) / 2))
    }

    /// chibbi-desktop-cute's `own_pieces`: what belongs to a frame is its main piece, anything at
    /// least a quarter of that size, and smaller bits lying wholly inside the box. Bits cut off at
    /// the box's edge are a neighbour's hair or half of someone else's icon, so they go. The soft
    /// rim (2 px) around the kept pieces stays. Returns a mask the size of `r`.
    private func ownPieces(in r: CGRect, effect: Bool, eligible: (Int, Int) -> Bool) -> [Bool] {
        let x0 = Int(r.minX), y0 = Int(r.minY), w = Int(r.width), h = Int(r.height)
        var solid = [Bool](repeating: false, count: w * h)
        for y in 0..<h {
            for x in 0..<w where alpha[(y0 + y) * width + x0 + x] > 127 && eligible(x0 + x, y0 + y) { solid[y * w + x] = true }
        }
        // Join hair strands and the soft gaps between a body's parts before counting pieces.
        let closed = Self.morphBox(Self.morphBox(solid, w, h, radius: 2, erode: false), w, h, radius: 2, erode: true)
        for i in 0..<(w * h) where closed[i] { solid[i] = true }
        let (lab, sizes, touchesEdge) = Self.pieces(solid, w, h)
        guard sizes.count > 1, let biggest = sizes.max() else { return [Bool](repeating: true, count: w * h) }
        let keep = sizes.indices.map { k in
            sizes[k] == biggest || Double(sizes[k]) >= 0.25 * Double(biggest) || (!touchesEdge[k] && (effect || sizes[k] >= 6))
        }
        var kept = [Bool](repeating: false, count: w * h)
        for i in 0..<(w * h) where lab[i] >= 0 && keep[Int(lab[i])] { kept[i] = true }
        return Self.morphBox(kept, w, h, radius: 2, erode: false)
    }

    /// 8-connected pieces of a w×h mask: a label per pixel (-1 when empty), each piece's size,
    /// and whether it touches the mask's edge.
    private static func pieces(_ m: [Bool], _ w: Int, _ h: Int) -> (labels: [Int32], sizes: [Int], touchesEdge: [Bool]) {
        var lab = [Int32](repeating: -1, count: w * h)
        var sizes: [Int] = [], touchesEdge: [Bool] = []
        var stack: [Int] = []
        for start in 0..<(w * h) where m[start] && lab[start] < 0 {
            let id = Int32(sizes.count)
            var count = 0, edge = false
            lab[start] = id
            stack.append(start)
            while let i = stack.popLast() {
                count += 1
                let x = i % w, y = i / w
                if x == 0 || y == 0 || x == w - 1 || y == h - 1 { edge = true }
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                        let j = ny * w + nx
                        if m[j] && lab[j] < 0 { lab[j] = id; stack.append(j) }
                    }
                }
            }
            sizes.append(count)
            touchesEdge.append(edge)
        }
        return (lab, sizes, touchesEdge)
    }

    /// Separable square dilation/erosion of a w×h mask; outside the mask counts as empty.
    private static func morphBox(_ m: [Bool], _ w: Int, _ h: Int, radius r: Int, erode: Bool) -> [Bool] {
        var tmp = m, out = m
        for y in 0..<h {
            for x in 0..<w {
                var any = false, all = true
                for k in (x - r)...(x + r) {
                    if k >= 0 && k < w && m[y * w + k] { any = true } else { all = false }
                }
                tmp[y * w + x] = erode ? all : any
            }
        }
        for y in 0..<h {
            for x in 0..<w {
                var any = false, all = true
                for k in (y - r)...(y + r) {
                    if k >= 0 && k < h && tmp[k * w + x] { any = true } else { all = false }
                }
                out[y * w + x] = erode ? all : any
            }
        }
        return out
    }

    // MARK: Frame extraction

    /// Items whose centre lies in `region` (pixel coords, top-left origin), left to right.
    func items(in region: CGRect, majorOnly: Bool = true) -> [Item] {
        items.filter { (!majorOnly || $0.isMajor) && region.contains(CGPoint(x: $0.rect.midX, y: $0.rect.midY)) }
            .sorted { $0.rect.minX < $1.rect.minX }
    }

    /// Builds a premultiplied CGImage of `rect`, keeping only pixels that belong to
    /// `components` (or every non-label foreground pixel when `components` is nil).
    func image(rect: CGRect, components keep: Set<Int32>?, drop: Set<Int32> = [],
               own: ((Int, Int) -> Bool)? = nil) -> (CGImage, [UInt8])? {
        let r = rect.integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        let x0 = Int(r.minX), y0 = Int(r.minY), w = Int(r.width), h = Int(r.height)
        guard w > 0, h > 0 else { return nil }
        var out = [UInt8](repeating: 0, count: w * h * 4)
        var mask = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let p = (y0 + y) * width + (x0 + x)
                let a = alpha[p]
                if a == 0 || erased(x0 + x, y0 + y) { continue }
                let l = labels[p]
                if let keep {
                    // Feathered fringe pixels may be unlabelled; keep them if a labelled neighbour is ours.
                    if l >= 0 { if !keep.contains(l) { continue } }
                    else if !neighbourIn(keep, p) { continue }
                } else if l >= 0 && (labelComponents.contains(l) || drop.contains(l)) { continue }
                else if l < 0 && !drop.isEmpty && neighbourIn(drop, p) { continue }
                if let own, !own(x0 + x, y0 + y) { continue }
                let i = p * 4, o = (y * w + x) * 4
                // Already premultiplied: by the matte (real alpha or a coloured background), or,
                // on a black background, by the background itself.
                out[o] = min(rgba[i], a); out[o + 1] = min(rgba[i + 1], a); out[o + 2] = min(rgba[i + 2], a)
                out[o + 3] = a
                mask[y * w + x] = a
            }
        }
        let data = Data(out) as CFData
        guard let provider = CGDataProvider(data: data),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return (cg, mask)
    }

    private func neighbourIn(_ keep: Set<Int32>, _ p: Int) -> Bool {
        let x = p % width, y = p / width
        for dy in -2...2 {
            for dx in -2...2 {
                let nx = x + dx, ny = y + dy
                if nx < 0 || ny < 0 || nx >= width || ny >= height { continue }
                let l = labels[ny * width + nx]
                if l >= 0 && keep.contains(l) { return true }
            }
        }
        return false
    }

    /// Horizontal centre of mass of an item's main component, in pixels relative to the sheet.
    func centreOfMass(_ item: Item) -> CGFloat {
        let c = components[Int(item.mainComponent)]
        return CGFloat(c.sumX) / CGFloat(max(1, c.count))
    }

    func mainRect(_ item: Item) -> CGRect {
        let c = components[Int(item.mainComponent)]
        return CGRect(x: c.minX, y: c.minY, width: c.w, height: c.h)
    }

    // MARK: Debug

    /// Writes the keyed sheet over a bright backdrop with every detected item boxed and numbered.
    func writeDebug(to url: URL, regions: [(String, CGRect)] = []) {
        let w = width, h = height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        ctx.setFillColor(CGColor(red: 0.35, green: 0.75, blue: 0.85, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        if let (img, _) = image(rect: CGRect(x: 0, y: 0, width: w, height: h), components: nil) {
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: CGFloat(h) - r.maxY, width: r.width, height: r.height) }
        for (name, r) in regions {
            ctx.setStrokeColor(CGColor(red: 1, green: 0.9, blue: 0, alpha: 0.9))
            ctx.setLineWidth(2)
            ctx.stroke(flip(r))
            (name as NSString).draw(at: CGPoint(x: r.minX + 3, y: CGFloat(h) - r.minY - 16),
                                    withAttributes: [.font: NSFont.boldSystemFont(ofSize: 13), .foregroundColor: NSColor.yellow])
        }
        for (i, item) in items.enumerated() {
            ctx.setStrokeColor(item.isMajor ? CGColor(red: 0, green: 0.8, blue: 0, alpha: 1)
                                            : CGColor(red: 0, green: 0, blue: 1, alpha: 1))
            ctx.setLineWidth(1)
            ctx.stroke(flip(item.rect))
            ("\(i)" as NSString).draw(at: CGPoint(x: item.rect.minX + 2, y: CGFloat(h) - item.rect.maxY + 2),
                                      withAttributes: [.font: NSFont.boldSystemFont(ofSize: 11), .foregroundColor: NSColor.red,
                                                       .backgroundColor: NSColor.white])
        }
        for id in labelComponents {
            let c = components[Int(id)]
            ctx.setStrokeColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
            ctx.stroke(flip(CGRect(x: c.minX, y: c.minY, width: c.w, height: c.h)))
        }
        NSGraphicsContext.restoreGraphicsState()
        guard let out = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, out, nil)
        CGImageDestinationFinalize(dest)
    }
}
