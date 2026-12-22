import AppKit
import Vision

/// High-quality background removal using Apple's Vision subject-lifting model
/// (the same one behind "Lift subject from background" in Photos and Preview).
///
/// Each frame is cut out of the original sheet with some padding and run through the
/// model on its own, so every sprite gets the model's full resolution. The resulting
/// soft mask becomes the alpha channel of a clean, transparent copy of the sheet.
enum Matting {
    struct Result {
        var mask: [Float]
        var instanceAreas: [Double]
    }

    /// Soft foreground mask (0…1, same size as `image`). Instances smaller than
    /// `minFraction` of the biggest one (stray icons, bits of the neighbouring frame) are left out.
    @available(macOS 14.0, *)
    static func foregroundMask(_ image: CGImage, minFraction: Double) throws -> Result? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])
        guard let obs = request.results?.first, !obs.allInstances.isEmpty else { return nil }
        let w = image.width, h = image.height

        func read(_ instances: IndexSet) throws -> [Float]? {
            let buf = try obs.generateScaledMaskForImage(forInstances: instances, from: handler)
            CVPixelBufferLockBaseAddress(buf, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(buf, .readOnly) }
            guard CVPixelBufferGetWidth(buf) == w, CVPixelBufferGetHeight(buf) == h,
                  let base = CVPixelBufferGetBaseAddress(buf) else { return nil }
            let bpr = CVPixelBufferGetBytesPerRow(buf)
            let format = CVPixelBufferGetPixelFormatType(buf)
            var out = [Float](repeating: 0, count: w * h)
            for y in 0..<h {
                let row = base.advanced(by: y * bpr)
                for x in 0..<w {
                    switch format {
                    case kCVPixelFormatType_OneComponent8:
                        out[y * w + x] = Float(row.load(fromByteOffset: x, as: UInt8.self)) / 255
                    case kCVPixelFormatType_OneComponent16Half:
                        out[y * w + x] = Float(row.load(fromByteOffset: x * 2, as: Float16.self))
                    default:
                        out[y * w + x] = row.load(fromByteOffset: x * 4, as: Float32.self)
                    }
                }
            }
            return out
        }

        // Measure each instance, keep the substantial ones.
        var areas: [(Int, Double)] = []
        for i in obs.allInstances {
            guard let m = try read(IndexSet(integer: i)) else { continue }
            areas.append((i, m.reduce(0) { $0 + Double($1) }))
        }
        let biggest = areas.map(\.1).max() ?? 0
        let keep = IndexSet(areas.filter { $0.1 >= biggest * minFraction }.map(\.0))
        guard !keep.isEmpty, let mask = try read(keep) else { return nil }
        return Result(mask: mask, instanceAreas: areas.map(\.1).sorted(by: >))
    }

    /// Writes a transparent PNG of the sheet. Returns how many regions were processed.
    static func prepare(config cfg: PetConfig, sheetURL: URL, outURL: URL, log: (String) -> Void) throws -> Int {
        guard #available(macOS 14.0, *) else {
            throw SpriteError.message("Vision background removal needs macOS 14 or later")
        }
        let exclude = (cfg.exclude ?? []).map { CGRect(x: $0[0], y: $0[1], width: $0[2] - $0[0], height: $0[3] - $0[1]) }
        guard let slicer = SheetSlicer(url: sheetURL, tolerance: cfg.tolerance ?? 16, exclude: exclude,
                                       strongThreshold: Float(cfg.strongThreshold ?? 48)) else {
            throw SpriteError.message("Couldn't read \(sheetURL.path)")
        }
        // Every frame (keep only the character) and every effect icon (keep everything).
        var jobs: [(rect: CGRect, minFraction: Double, name: String, keep: [UInt8]?)] = []
        for (name, s) in cfg.sections.sorted(by: { $0.key < $1.key }) where s.region?.count == 4 && s.sheet == nil && s.frames == nil {
            guard let reg = s.region else { continue }
            let r = CGRect(x: reg[0], y: reg[1], width: reg[2] - reg[0], height: reg[3] - reg[1])
            for (i, sl) in slicer.slices(region: r, count: s.count ?? 1).enumerated() {
                jobs.append((sl.rect, 0.12, "\(name)[\(i)]", sl.mask))
            }
        }
        for (name, e) in (cfg.effects ?? [:]).sorted(by: { $0.key < $1.key }) where e.count == 4 {
            jobs.append((CGRect(x: e[0], y: e[1], width: e[2], height: e[3]), 0, name, nil))
        }
        let W = slicer.width, H = slicer.height
        let bounds = CGRect(x: 0, y: 0, width: W, height: H)
        var mask = [Float](repeating: 0, count: W * H)
        func lum(_ p: Int) -> Int {
            let i = p * 4
            return (299 * Int(slicer.rgba[i]) + 587 * Int(slicer.rgba[i + 1]) + 114 * Int(slicer.rgba[i + 2])) / 1000
        }
        var bridged = 0
        for (i, job) in jobs.enumerated() {
            let pr = job.rect.insetBy(dx: -14, dy: -14).integral.intersection(bounds)
            guard let crop = slicer.source.cropping(to: pr) else { continue }
            let r = job.rect.integral.intersection(bounds)
            guard let res = try foregroundMask(crop, minFraction: job.minFraction) else {
                log("  \(job.name): no subject found, keeping the colour-key cut")
                for y in Int(r.minY)..<Int(r.maxY) {
                    for x in Int(r.minX)..<Int(r.maxX) {
                        let p = y * W + x
                        mask[p] = max(mask[p], Float(slicer.alpha[p]) / 255)
                    }
                }
                continue
            }
            if res.instanceAreas.count > 1 {
                let parts = res.instanceAreas.map { String(Int($0)) }.joined(separator: ", ")
                log("  \(job.name): \(res.instanceAreas.count) subjects (areas \(parts))")
            }
            // Only write the pixels the slicer kept for this frame, so padding never pulls in a
            // neighbour and icons it dropped stay dropped.
            let cw = crop.width, x0 = Int(pr.minX), y0 = Int(pr.minY)
            let rx0 = Int(r.minX), ry0 = Int(r.minY), rx1 = Int(r.maxX), ry1 = Int(r.maxY), rw = rx1 - rx0
            for y in ry0..<ry1 {
                for x in rx0..<rx1 {
                    var v = res.mask[(y - y0) * cw + (x - x0)]
                    if let keep = job.keep, keep.count == rw * (ry1 - ry0) { v = min(v, Float(keep[(y - ry0) * rw + (x - rx0)]) / 255) }
                    let p = y * W + x
                    if v > mask[p] { mask[p] = v }
                }
            }
            // Where touching sprites were cut apart, the dark glow that joined them leaves a stub on
            // the frame's edge. Peel dark pixels back from such cuts (at most 7 px).
            if job.keep != nil {
                var stack: [Int] = []
                var seen = Set<Int>()
                for (edge, outside) in [(rx0, rx0 - 1), (rx1 - 1, rx1)] where outside >= 0 && outside < W {
                    for y in ry0..<ry1 {
                        let p = y * W + edge, q = y * W + outside
                        if mask[p] > 0.08 && lum(p) < 80 && slicer.alpha[q] > 0 && lum(q) < 80 { stack.append(p); seen.insert(p) }
                    }
                }
                while let p = stack.popLast() {
                    mask[p] = 0; bridged += 1
                    let x = p % W, y = p / W
                    for dy in -1...1 {
                        for dx in -1...1 {
                            let nx = x + dx, ny = y + dy
                            guard nx >= rx0, nx < rx1, ny >= ry0, ny < ry1, min(nx - rx0, rx1 - 1 - nx) <= 7 else { continue }
                            let q = ny * W + nx
                            if !seen.contains(q) && mask[q] > 0.08 && lum(q) < 80 { seen.insert(q); stack.append(q) }
                        }
                    }
                }
            }
            if (i + 1) % 25 == 0 { log("  \(i + 1)/\(jobs.count) done") }
        }
        log("  peeled \(bridged) px of dark bridges between touching frames")
        if let dump = ProcessInfo.processInfo.environment["PET_DUMP_MASK"] {
            var g = mask.map { UInt8(max(0, min(255, $0 * 255))) }
            if let ctx = CGContext(data: &g, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W,
                                   space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
               let im = ctx.makeImage(),
               let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: dump) as CFURL, "public.png" as CFString, 1, nil) {
                CGImageDestinationAddImage(d, im, nil); CGImageDestinationFinalize(d)
            }
        }
        // Peel dark smudges (scribbles, smoke, shadow bands) that touch the outside, inside the
        // areas pet.json lists. Bright art (hair, stars) stops the peel, so it stays intact.
        for c in cfg.cleanDark ?? [] where c.count == 4 {
            let r = CGRect(x: c[0], y: c[1], width: c[2] - c[0], height: c[3] - c[1]).integral.intersection(bounds)
            if r.isEmpty { continue }
            let rx0 = Int(r.minX), ry0 = Int(r.minY), rx1 = Int(r.maxX), ry1 = Int(r.maxY)
            func inside(_ x: Int, _ y: Int) -> Bool { x >= rx0 && x < rx1 && y >= ry0 && y < ry1 }
            var stack: [Int] = [], peeled = 0
            var seen = Set<Int>()
            // Seeds: dark visible pixels next to a transparent one.
            for y in ry0..<ry1 {
                for x in rx0..<rx1 {
                    let p = y * W + x
                    guard mask[p] > 0.08, lum(p) < 80 else { continue }
                    var edge = false
                    for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                        let nx = x + dx, ny = y + dy
                        if nx < 0 || ny < 0 || nx >= W || ny >= H || mask[ny * W + nx] <= 0.08 || slicer.alpha[ny * W + nx] == 0 { edge = true }
                    }
                    if edge { stack.append(p); seen.insert(p) }
                }
            }
            while let p = stack.popLast() {
                mask[p] = 0; peeled += 1
                let x = p % W, y = p / W
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        guard inside(nx, ny) else { continue }
                        let q = ny * W + nx
                        if !seen.contains(q) && mask[q] > 0.08 && lum(q) < 80 { seen.insert(q); stack.append(q) }
                    }
                }
            }
            log("  cleaned \(peeled) dark px in \(c.map { Int($0) })")
        }
        // Alpha from the model, never more than the colour key allows (so neither the background
        // nor caption labels can come back).
        var alphaF = [Float](repeating: 0, count: W * H)
        for p in 0..<(W * H) {
            var a = min(mask[p], Float(slicer.alpha[p]) / 255)
            if a < 0.08 { a = 0 } else if a > 0.92 { a = 1 }
            alphaF[p] = a
        }
        // Edges for light backgrounds, frame by frame.
        var outline = [Float](repeating: 0, count: W * H)
        var faded = 0, specks = 0
        for job in jobs where job.keep != nil {
            let r = job.rect.integral.intersection(bounds)
            let st = refineEdges(alpha: &alphaF, outline: &outline, rect: r, width: W, lum: lum)
            faded += st.faded; specks += st.specks
        }
        // Last sweep, after outlining: anything under 80 px not joined to a sprite goes.
        for job in jobs where job.keep != nil {
            let r = job.rect.integral.insetBy(dx: -2, dy: -2).intersection(bounds)
            let x0 = Int(r.minX), y0 = Int(r.minY), w = Int(r.width), h = Int(r.height)
            var comp = [Int](repeating: -1, count: w * h)
            var groups: [[Int]] = []
            func on(_ i: Int) -> Bool { let p = (y0 + i / w) * W + x0 + i % w; return alphaF[p] + outline[p] * (1 - alphaF[p]) >= 0.5 }
            for s0 in 0..<(w * h) where comp[s0] < 0 && on(s0) {
                var members = [s0]; comp[s0] = groups.count
                var k = 0
                while k < members.count {
                    let i = members[k]; k += 1
                    let x = i % w, y = i / w
                    for dy in -1...1 { for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                        let j = ny * w + nx
                        if comp[j] < 0 && on(j) { comp[j] = groups.count; members.append(j) }
                    } }
                }
                groups.append(members)
            }
            let biggest = groups.map(\.count).max() ?? 0
            for g in groups where g.count < 80 && g.count < biggest {
                for i in g {
                    // The bit and the faint ring around it.
                    let gx = i % w, gy = i / w
                    for dy in -2...2 { for dx in -2...2 {
                        let nx = gx + dx, ny = gy + dy
                        guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                        let j = ny * w + nx
                        if j == i || !on(j) { let p = (y0 + ny) * W + x0 + nx; alphaF[p] = 0; outline[p] = 0 }
                    } }
                }
                specks += g.count
            }
        }
        log("  faded \(faded) px of dark halo around light edges, removed \(specks) px of specks")
        // Compose. The sheet sits on black, so its colours are already premultiplied against
        // black: keep them, clamped to the alpha. The outline goes underneath.
        let ink: (Float, Float, Float) = (22, 16, 26)
        var out = [UInt8](repeating: 0, count: W * H * 4)
        for p in 0..<(W * H) {
            let a = alphaF[p], ol = outline[p] * (1 - a)
            if a + ol <= 0.004 { continue }
            let a8 = UInt8(min(255, ((a + ol) * 255).rounded()))
            let i = p * 4
            let base = UInt8((a * 255).rounded())
            for k in 0..<3 {
                let c = Float(min(slicer.rgba[i + k], base))
                let inkK = k == 0 ? ink.0 : (k == 1 ? ink.1 : ink.2)
                out[i + k] = UInt8(min(Float(a8), c + inkK * ol).rounded())
            }
            out[i + 3] = a8
        }
        guard let provider = CGDataProvider(data: Data(out) as CFData),
              let img = CGImage(width: W, height: H, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: W * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent),
              let dest = CGImageDestinationCreateWithURL(outURL as CFURL, "public.png" as CFString, 1, nil)
        else { throw SpriteError.message("Couldn't write \(outURL.path)") }
        CGImageDestinationAddImage(dest, img, nil)
        guard CGImageDestinationFinalize(dest) else { throw SpriteError.message("Couldn't write \(outURL.path)") }
        return jobs.count
    }
    /// Makes a frame look clean on light backgrounds:
    /// 1. The art has a dark glow/ink ring drawn around it (invisible on the original black
    ///    background). Where that ring wraps light parts (hair, skin), it's faded out by its
    ///    brightness, so black becomes transparent while light pixels stay. Where dark parts
    ///    (dress, shoes, bow) form the edge, nothing is removed.
    /// 2. Loose specks are deleted.
    /// 3. A thin, even outline is drawn around what's left.
    static func refineEdges(alpha: inout [Float], outline: inout [Float], rect r: CGRect, width W: Int,
                            lum: (Int) -> Int) -> (faded: Int, specks: Int) {
        let x0 = Int(r.minX), y0 = Int(r.minY), w = Int(r.width), h = Int(r.height)
        guard w > 2, h > 2 else { return (0, 0) }
        @inline(__always) func gp(_ x: Int, _ y: Int) -> Int { (y0 + y) * W + (x0 + x) }
        let n = w * h
        var L = [Int](repeating: 0, count: n)
        for y in 0..<h { for x in 0..<w { L[y * w + x] = lum(gp(x, y)) } }
        func opaque(_ i: Int) -> Bool { alpha[gp(i % w, i / w)] >= 0.5 }

        // Distance (8-connected steps) to the nearest transparent pixel, capped.
        var dist = [Int](repeating: 99, count: n)
        var queue: [Int] = []
        for i in 0..<n {
            let x = i % w, y = i / w
            if !opaque(i) { dist[i] = 0; queue.append(i) }
            else if x == 0 || y == 0 || x == w - 1 || y == h - 1 { dist[i] = 1; queue.append(i) }
        }
        var head = 0
        while head < queue.count {
            let i = queue[head]; head += 1
            let d = dist[i]; if d >= 6 { continue }
            let x = i % w, y = i / w
            for dy in -1...1 { for dx in -1...1 {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                let j = ny * w + nx
                if dist[j] > d + 1 { dist[j] = d + 1; queue.append(j) }
            } }
        }
        // Share of bright pixels among the opaque ones nearby (radius 4), via summed-area tables.
        var sb = [Int](repeating: 0, count: (w + 1) * (h + 1)), so = sb
        for y in 0..<h {
            var rb = 0, ro = 0
            for x in 0..<w {
                let i = y * w + x
                if opaque(i) { ro += 1; if L[i] > 90 { rb += 1 } }
                sb[(y + 1) * (w + 1) + x + 1] = sb[y * (w + 1) + x + 1] + rb
                so[(y + 1) * (w + 1) + x + 1] = so[y * (w + 1) + x + 1] + ro
            }
        }
        func brightShare(_ x: Int, _ y: Int) -> Double {
            let ax = max(0, x - 4), ay = max(0, y - 4), bx = min(w, x + 5), by = min(h, y + 5)
            func q(_ t: [Int]) -> Int { t[by * (w + 1) + bx] - t[ay * (w + 1) + bx] - t[by * (w + 1) + ax] + t[ay * (w + 1) + ax] }
            let o = q(so)
            return o == 0 ? 0 : Double(q(sb)) / Double(o)
        }
        // 1. Fade the dark ring around light parts, walking in from the outside.
        func halo(_ i: Int) -> Bool {
            let x = i % w, y = i / w
            let a = alpha[gp(x, y)]
            if a <= 0 || L[i] >= 70 { return false }
            let limit = L[i] < 30 ? 5 : 4
            return dist[i] <= limit && brightShare(x, y) >= 0.25
        }
        var seen = [Bool](repeating: false, count: n)
        var stack: [Int] = []
        for i in 0..<n where dist[i] <= 1 && halo(i) { seen[i] = true; stack.append(i) }
        var faded = 0
        while let i = stack.popLast() {
            let x = i % w, y = i / w, p = gp(x, y)
            let la = max(0, min(1, Float(L[i] - 8) / 62))
            if la < alpha[p] { alpha[p] = la < 0.08 ? 0 : la; faded += 1 }
            for dy in -1...1 { for dx in -1...1 {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                let j = ny * w + nx
                if !seen[j] && halo(j) { seen[j] = true; stack.append(j) }
            } }
        }
        // 2. Delete loose specks (under 60 px) that aren't the character.
        var comp = [Int](repeating: -1, count: n)
        var sizes: [Int] = []
        for s0 in 0..<n where comp[s0] < 0 && alpha[gp(s0 % w, s0 / w)] >= 0.5 {
            let id = sizes.count
            var members = [s0]; comp[s0] = id
            var k = 0
            while k < members.count {
                let i = members[k]; k += 1
                let x = i % w, y = i / w
                for dy in -1...1 { for dx in -1...1 {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                    let j = ny * w + nx
                    if comp[j] < 0 && alpha[gp(nx, ny)] >= 0.5 { comp[j] = id; members.append(j) }
                } }
            }
            sizes.append(members.count)
        }
        var specks = 0
        if let biggest = sizes.max() {
            for i in 0..<n where comp[i] >= 0 && sizes[comp[i]] < 60 && sizes[comp[i]] < biggest {
                alpha[gp(i % w, i / w)] = 0; specks += 1
            }
        }
        // 3. Trim small dark bumps on the edge (narrower than 5 px: leftovers of a neighbouring
        //    frame or of the glow) so the outline follows a clean shape.
        var solid = [Bool](repeating: false, count: n)
        for i in 0..<n { solid[i] = alpha[gp(i % w, i / w)] >= 0.5 }
        func morph(_ m: [Bool], _ r: Int, erode: Bool) -> [Bool] {
            // Separable square min (erode) / max (dilate) filter; outside counts as empty.
            var tmp = m, out = m
            for y in 0..<h { for x in 0..<w {
                var any = false, all = true
                for k in (x - r)...(x + r) {
                    let v = k >= 0 && k < w ? m[y * w + k] : false
                    if v { any = true } else { all = false }
                }
                tmp[y * w + x] = erode ? all : any
            } }
            for y in 0..<h { for x in 0..<w {
                var any = false, all = true
                for k in (y - r)...(y + r) {
                    let v = k >= 0 && k < h ? tmp[k * w + x] : false
                    if v { any = true } else { all = false }
                }
                out[y * w + x] = erode ? all : any
            } }
            return out
        }
        let opened = morph(morph(solid, 2, erode: true), 2, erode: false)
        var trimmed = 0
        for i in 0..<n where solid[i] && !opened[i] && L[i] < 45 && dist[i] <= 3 {
            alpha[gp(i % w, i / w)] = 0; solid[i] = false; trimmed += 1
        }
        // 4. A crisp dark outline just outside the silhouette, about 1.5 px: solid next to it,
        //    lighter one step further out (smooths the stair-steps).
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                if solid[i] { continue }
                var near1 = false, near2 = false
                for dy in -2...2 { for dx in -2...2 where !(dx == 0 && dy == 0) {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, ny >= 0, nx < w, ny < h, solid[ny * w + nx] else { continue }
                    if abs(dx) <= 1 && abs(dy) <= 1 { near1 = true } else if abs(dx) + abs(dy) <= 3 { near2 = true }
                } }
                let o: Float = near1 ? 1.0 : (near2 ? 0.4 : 0)
                let p = gp(x, y)
                // Faint leftovers away from her body (wisps of glow) go.
                if o == 0 && alpha[p] > 0 { alpha[p] = 0 }
                if o > outline[p] { outline[p] = o }
            }
        }
        _ = trimmed
        return (faded, specks)
    }
}
