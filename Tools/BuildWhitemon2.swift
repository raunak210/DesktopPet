import AppKit
import ImageIO

// Cuts the supplied Whitemon 2 sheet into one transparent atlas of cleaned, aligned poses
// and writes the matching whitemon2.json. Nothing is generated: every pose is the supplied
// drawing, except two small drawn props (a ramen bowl and a toy bunny) the sheet lacks.
// Edit Resources/whitemon2-art.json, then run this again.

private struct Art: Decodable {
    struct Pose: Decodable {
        let rect: [Double]          // x0, y0, x1, y1 on the sheet
        let unit: Double            // height of an upright drawing in this part of the sheet
        let erase: [[Double]]?      // smudges and stray icons: rects, or x,y polygons
        let keepPurple: Bool?       // props share the sheet's purple, so don't clean it off
        let align: String?          // pose to line this one up with ("stand" when left out)
        let mirror: Bool?
        let prop: String?
    }
    struct Anim: Codable { let frames: [String]; let fps: Double; let loop: Bool?; let faces: String?; let motion: String? }
    let name: String
    let source: String
    let atlas: String
    let cell: Int
    let columns: Int
    let height: Double              // atlas pixels for an upright pose
    let floor: Int                  // transparent rows under the feet
    let bodyHalfWidth: Double
    let order: [String]
    let poses: [String: Pose]
    let animations: [String: Anim]
}

/// A premultiplied RGBA image, row 0 at the top.
private struct Pixels {
    var w: Int, h: Int, px: [UInt8]
    init(w: Int, h: Int) { self.w = w; self.h = h; px = [UInt8](repeating: 0, count: w * h * 4) }
    init(_ image: CGImage) {
        self.init(w: image.width, h: image.height)
        draw { $0.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)) }
    }
    func alpha(_ p: Int) -> UInt8 { px[p * 4 + 3] }
    mutating func clear(_ p: Int) { for c in 0..<4 { px[p * 4 + c] = 0 } }
    mutating func draw(_ body: (CGContext) -> Void) {
        let (w, h) = (w, h)
        px.withUnsafeMutableBytes {
            let c = CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.interpolationQuality = .high
            body(c)
        }
    }
    var image: CGImage {
        CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: CGDataProvider(data: Data(px) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }
    func neighbours(_ p: Int) -> [Int] {
        let x = p % w, y = p / w
        var out: [Int] = []
        for dy in -1...1 { for dx in -1...1 where (dx, dy) != (0, 0) && x + dx >= 0 && x + dx < w && y + dy >= 0 && y + dy < h {
            out.append((y + dy) * w + x + dx)
        } }
        return out
    }

    /// Peels leftover sheet purple off the outside. The dark outline stops it reaching the drawing.
    mutating func peelPurple() {
        var seen = [Bool](repeating: false, count: w * h), queue: [Int] = []
        func visit(_ p: Int, _ px: [UInt8], _ seen: inout [Bool], _ queue: inout [Int]) {
            guard !seen[p] else { return }
            seen[p] = true
            let a = Int(px[p * 4 + 3])
            guard a > 12 else { queue.append(p); return }
            let r = Int(px[p * 4]) * 255 / a, g = Int(px[p * 4 + 1]) * 255 / a, b = Int(px[p * 4 + 2]) * 255 / a
            if r > 95 && b > 130 && b > g + 28 && r > g + 8 && b > r + 8 { queue.append(p) }
        }
        for p in 0..<(w * h) where p % w == 0 || p % w == w - 1 || p < w || p >= w * (h - 1) { visit(p, px, &seen, &queue) }
        var head = 0
        while head < queue.count {
            let p = queue[head]; head += 1
            clear(p)
            for n in neighbours(p) { visit(n, px, &seen, &queue) }
        }
    }

    /// Keeps the character and whatever touches it; drops detached specks and icons.
    mutating func keepLargestPiece() {
        var label = [Int](repeating: -1, count: w * h), sizes: [Int] = []
        for start in 0..<(w * h) where label[start] < 0 && alpha(start) > 90 {
            var stack = [start], n = 0
            label[start] = sizes.count
            while let p = stack.popLast() {
                n += 1
                for q in neighbours(p) where label[q] < 0 && alpha(q) > 90 { label[q] = sizes.count; stack.append(q) }
            }
            sizes.append(n)
        }
        guard let best = sizes.indices.max(by: { sizes[$0] < sizes[$1] }) else { return }
        // The soft edge (2 px) around the kept piece stays.
        var keep = label.map { $0 == best }
        for _ in 0..<2 {
            let old = keep
            for p in 0..<(w * h) where !old[p] && neighbours(p).contains(where: { old[$0] }) { keep[p] = label[p] < 0 || label[p] == best }
        }
        for p in 0..<(w * h) where !keep[p] { clear(p) }
    }

    func trimmed() -> Pixels {
        var x0 = w, x1 = -1, y0 = h, y1 = -1
        for p in 0..<(w * h) where alpha(p) > 24 { x0 = min(x0, p % w); x1 = max(x1, p % w); y0 = min(y0, p / w); y1 = max(y1, p / w) }
        var out = Pixels(w: x1 - x0 + 1, h: y1 - y0 + 1)
        for y in 0..<out.h { for x in 0..<(out.w * 4) { out.px[y * out.w * 4 + x] = px[((y + y0) * w + x0) * 4 + x] } }
        return out
    }

    var centre: Double {
        var sum = 0.0, n = 0.0
        for p in 0..<(w * h) where alpha(p) > 127 { sum += Double(p % w); n += 1 }
        return sum / max(1, n)
    }
}

@main struct BuildWhitemon2 {
    static func main() throws {
        let resources = URL(fileURLWithPath: "Resources")
        let art = try JSONDecoder().decode(Art.self, from: Data(contentsOf: resources.appendingPathComponent("whitemon2-art.json")))
        guard let sheet = SheetSlicer(url: resources.appendingPathComponent(art.source), tolerance: 40) else {
            throw SpriteError.message("Cannot read \(art.source)")
        }
        guard Set(art.order) == Set(art.poses.keys), art.order.count == art.poses.count else {
            throw SpriteError.message("\"order\" must list every pose once")
        }
        let cell = art.cell

        func cut(_ name: String) throws -> Pixels {
            let pose = art.poses[name]!, r = pose.rect
            sheet.erase = (pose.erase ?? []).map { v in
                if v.count == 4 { return CGPath(rect: CGRect(x: v[0], y: v[1], width: v[2] - v[0], height: v[3] - v[1]), transform: nil) }
                let p = CGMutablePath()
                p.addLines(between: stride(from: 0, to: v.count, by: 2).map { CGPoint(x: v[$0], y: v[$0 + 1]) })
                p.closeSubpath()
                return p
            }
            defer { sheet.erase = [] }
            guard let slice = sheet.slice(rect: CGRect(x: r[0], y: r[1], width: r[2] - r[0], height: r[3] - r[1])) else {
                throw SpriteError.message("Nothing found for pose \(name)")
            }
            var p = Pixels(slice.image)
            if pose.keepPurple != true { p.peelPurple() }
            p.keepLargestPiece()
            return p.trimmed()
        }

        /// The pose in its cell, feet on the floor line, shifted sideways by `dx`.
        func placed(_ name: String, _ p: Pixels, dx: Double) -> Pixels {
            let pose = art.poses[name]!, k = art.height / pose.unit
            var out = Pixels(w: cell, h: cell)
            out.draw { ctx in
                if pose.mirror == true { ctx.translateBy(x: CGFloat(cell), y: 0); ctx.scaleBy(x: -1, y: 1) }
                ctx.draw(p.image, in: CGRect(x: Double(cell) / 2 - p.centre * k + dx, y: Double(art.floor), width: Double(p.w) * k, height: Double(p.h) * k))
                switch pose.prop {
                case "ramen": drawRamen(ctx, x: CGFloat(cell) / 2 - 14, y: CGFloat(art.floor))
                case "bunny": drawBunny(ctx, x: CGFloat(cell) / 2 - 14, y: CGFloat(art.floor))
                default: break
                }
            }
            return out
        }

        // Line poses up with their reference so switching between drawings doesn't slide the body.
        var cells: [String: Pixels] = [:], shift: [String: Double] = [:]
        func build(_ name: String) throws {
            guard cells[name] == nil else { return }
            let target = art.poses[name]!.align ?? "stand"
            guard art.poses[target] != nil else { throw SpriteError.message("\(name) aligns with unknown pose \(target)") }
            let p = try cut(name)
            var best = 0.0
            if target != name {
                try build(target)
                let a = cells[target]!, b = placed(name, p, dx: 0)
                var top = -1.0
                for dx in -30...30 {
                    var both = 0, either = 0
                    for y in stride(from: 0, to: cell, by: 2) { for x in stride(from: 0, to: cell, by: 2) {
                        let inA = a.alpha(y * cell + x) > 127
                        let bx = x - dx
                        let inB = bx >= 0 && bx < cell && b.alpha(y * cell + bx) > 127
                        if inA && inB { both += 1 }
                        if inA || inB { either += 1 }
                    } }
                    let score = Double(both) / Double(max(1, either)) - Double(abs(dx)) * 0.0001
                    if score > top { top = score; best = Double(dx) }
                }
            }
            shift[name] = best
            cells[name] = placed(name, p, dx: best)
        }
        for name in art.order { try build(name) }

        let rows = (art.order.count + art.columns - 1) / art.columns
        var atlas = Pixels(w: cell * art.columns, h: cell * rows)
        var sections: [String: Any] = [:]
        for (i, name) in art.order.enumerated() {
            let x0 = i % art.columns * cell, y0 = i / art.columns * cell, c = cells[name]!
            for y in 0..<cell {
                let from = y * cell * 4, to = ((y0 + y) * atlas.w + x0) * 4
                atlas.px.replaceSubrange(to..<(to + cell * 4), with: c.px[from..<(from + cell * 4)])
            }
            for p in 0..<(cell * cell) where p % cell == 0 || p % cell == cell - 1 || p < cell || p >= cell * (cell - 1) {
                guard c.alpha(p) < 10 else { throw SpriteError.message("Pose \(name) touches the edge of its cell") }
            }
            sections[name] = ["trim": false, "anchorX": cell / 2, "anchorY": art.floor, "frames": [[x0, y0, x0 + cell, y0 + cell]]] as [String: Any]
        }
        let out = resources.appendingPathComponent(art.atlas)
        let dest = CGImageDestinationCreateWithURL(out as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, atlas.image, nil)
        guard CGImageDestinationFinalize(dest) else { throw SpriteError.message("Cannot write \(out.path)") }

        // Particle icons are shared with the other pets.
        let base = try JSONSerialization.jsonObject(with: Data(contentsOf: resources.appendingPathComponent("pet.json"))) as! [String: Any]
        let effectsFile = (base["sheets"] as! [String: String])[base["effectsSheet"] as! String]!
        for (name, a) in art.animations { for f in a.frames where art.poses[f] == nil { throw SpriteError.message("\(name) uses unknown pose \(f)") } }
        let config: [String: Any] = [
            "name": art.name, "sheet": art.atlas, "baseHeight": art.height, "bodyHalfWidth": art.bodyHalfWidth,
            "sheets": ["effects": effectsFile], "effectsSheet": "effects", "effects": base["effects"]!, "sections": sections,
            "animations": try JSONSerialization.jsonObject(with: JSONEncoder().encode(art.animations)),
        ]
        let data = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys])
        try (data + Data("\n".utf8)).write(to: resources.appendingPathComponent("whitemon2.json"))
        let page = try String(contentsOfFile: "Tools/animation-preview.html", encoding: .utf8)
            .replacingOccurrences(of: "Mochi", with: art.name)
            .replacingOccurrences(of: "__PET_CONFIG__", with: String(data: data, encoding: .utf8)!)
        try page.write(toFile: "build/whitemon2-animations.html", atomically: true, encoding: .utf8)
        print("Wrote \(art.atlas) (\(art.order.count) poses, \(atlas.w)x\(atlas.h)) and whitemon2.json (\(art.animations.count) animations)")
    }

    private static let ink = CGColor(red: 0.07, green: 0.05, blue: 0.25, alpha: 1)

    private static func drawRamen(_ ctx: CGContext, x: CGFloat, y: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: x, y: y + 1)
        ctx.setLineWidth(2.2); ctx.setStrokeColor(ink); ctx.setLineCap(.round); ctx.setLineJoin(.round)
        let bowl = CGMutablePath()
        bowl.move(to: CGPoint(x: -27, y: 29))
        bowl.addCurve(to: CGPoint(x: 27, y: 29), control1: CGPoint(x: -23, y: -8), control2: CGPoint(x: 23, y: -8))
        bowl.closeSubpath()
        ctx.addPath(bowl); ctx.setFillColor(CGColor(red: 0.9, green: 0.3, blue: 0.36, alpha: 1)); ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(CGColor(red: 1, green: 0.86, blue: 0.53, alpha: 1))
        ctx.addEllipse(in: CGRect(x: -27, y: 23, width: 54, height: 12)); ctx.drawPath(using: .fillStroke)
        ctx.setStrokeColor(CGColor(red: 0.82, green: 0.59, blue: 0.23, alpha: 1)); ctx.setLineWidth(1.6)
        for i in 0..<4 {
            let nx = CGFloat(i * 10 - 18)
            ctx.move(to: CGPoint(x: nx, y: 27))
            ctx.addCurve(to: CGPoint(x: nx + 7, y: 31), control1: CGPoint(x: nx, y: 34), control2: CGPoint(x: nx + 7, y: 25)); ctx.strokePath()
        }
        ctx.setStrokeColor(CGColor(red: 0.42, green: 0.25, blue: 0.2, alpha: 1)); ctx.setLineWidth(2)
        for dy: CGFloat in [0, 5] { ctx.move(to: CGPoint(x: 8, y: 29 + dy)); ctx.addLine(to: CGPoint(x: 36, y: 42 + dy)); ctx.strokePath() }
        ctx.restoreGState()
    }

    private static func drawBunny(_ ctx: CGContext, x: CGFloat, y: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: x, y: y + 2)
        ctx.setLineWidth(2); ctx.setStrokeColor(ink)
        let pink = CGColor(red: 1, green: 0.78, blue: 0.85, alpha: 1), deep = CGColor(red: 0.96, green: 0.55, blue: 0.68, alpha: 1)
        func oval(_ r: CGRect, _ fill: CGColor, stroke: Bool = true) {
            ctx.setFillColor(fill); ctx.addEllipse(in: r); ctx.drawPath(using: stroke ? .fillStroke : .fill)
        }
        for side: CGFloat in [-1, 1] {
            ctx.saveGState()
            ctx.translateBy(x: side * 6, y: 36); ctx.rotate(by: -side * 0.18)
            oval(CGRect(x: -4.5, y: 0, width: 9, height: 22), pink); oval(CGRect(x: -2, y: 4, width: 4, height: 14), deep, stroke: false)
            ctx.restoreGState()
        }
        oval(CGRect(x: -13, y: 0, width: 26, height: 24), pink)
        for side: CGFloat in [-1, 1] { oval(CGRect(x: side * 9 - 5, y: -1, width: 10, height: 8), pink) }
        oval(CGRect(x: -15, y: 17, width: 30, height: 24), pink)
        for side: CGFloat in [-1, 1] {
            oval(CGRect(x: side * 6 - 1.7, y: 28, width: 3.4, height: 4.6), ink, stroke: false)
            oval(CGRect(x: side * 10 - 2.5, y: 23, width: 5, height: 3), deep, stroke: false)
        }
        oval(CGRect(x: -1.5, y: 25, width: 3, height: 2.4), deep, stroke: false)
        ctx.restoreGState()
    }
}
