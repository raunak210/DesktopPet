import AppKit
import ImageIO

// Reproducible, local animation authoring from the user's supplied drawings.
// This is not a generative model: it cuts poses, registers them and renders motion phases.
private struct SourceMap: Decodable {
    struct Pose: Decodable { let rects: [[Double]]; let height: Double }
    struct Action: Decodable { let pose: String; let sequence: [Int]; let motion: String; let faces: String? }
    let source: String
    let poses: [String: Pose]
    let actions: [String: Action]
}
private struct Atlas: Decodable { let id: String; let rows: [[String]] }
private struct Drawing { let image: CGImage; let width: CGFloat; let height: CGFloat; let centre: CGFloat }

@main struct BuildWhitemon {
    static let cell = 256
    static let count = 12
    static let floor: CGFloat = 30

    static func main() throws {
        let resources = URL(fileURLWithPath: "Resources")
        let source = try JSONDecoder().decode(SourceMap.self, from: Data(contentsOf: resources.appendingPathComponent("whitemon-source-map.json")))
        let atlases = try JSONDecoder().decode([Atlas].self, from: Data(contentsOf: resources.appendingPathComponent("whitemon-art.json")))
        guard let slicer = SheetSlicer(url: resources.appendingPathComponent(source.source), tolerance: 40) else {
            throw SpriteError.message("Cannot read supplied Whitemon sheet")
        }
        // Floating decorations are separate runtime particles. Remove detached specks,
        // caption fragments and motion strokes while keeping the connected character.
        let small = Set(slicer.components.enumerated().filter { $0.element.count < 1000 }.map { Int32($0.offset) })
        var poses: [String: [Drawing]] = [:]
        for (name, pose) in source.poses {
            let slices = try pose.rects.map { r -> SheetSlicer.Slice in
                guard let s = slicer.slice(rect: CGRect(x: r[0], y: r[1], width: r[2]-r[0], height: r[3]-r[1]), drop: small) else {
                    throw SpriteError.message("Empty source pose: \(name)")
                }
                return s
            }
            let heights = slices.map { Double($0.image.height) }.sorted()
            let scale = CGFloat(pose.height / heights[heights.count / 2])
            poses[name] = slices.map { Drawing(image: name == "fly" ? cleanFlightTrail($0.image) : $0.image, width: CGFloat($0.image.width) * scale,
                                             height: CGFloat($0.image.height) * scale, centre: $0.anchorX * scale) }
        }
        for atlas in atlases where atlas.id != "activities" {
            let width = cell * count, height = cell * atlas.rows.count
            let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.interpolationQuality = .high
            for (row, item) in atlas.rows.enumerated() {
                let name = item[0], action = source.actions[name]!
                for frame in 0..<count {
                    let t = Double(frame) / Double(count)
                    let progress = Double(frame) / Double(count - 1)
                    let sequenceIndex = min(action.sequence.count - 1, Int(t * Double(action.sequence.count)))
                    var drawing = poses[action.pose]![action.sequence[sequenceIndex]]
                    if name == "wake" || name == "recover" {
                        let stages = name == "wake" ? ["sleep", "lounge", "sit", "idle"] : ["ko", "lounge", "sit", "idle"]
                        drawing = poses[stages[min(3, frame / 3)]]![0]
                    }
                    if name == "ramen" || name == "eat" { drawing = poses["idle"]![0] }
                    ctx.saveGState()
                    ctx.translateBy(x: CGFloat(frame * cell + cell / 2), y: CGFloat((atlas.rows.count - row - 1) * cell) + floor)
                    let m = motion(action.motion, t: t, progress: progress)
                    ctx.translateBy(x: m.x, y: m.y)
                    ctx.rotate(by: m.angle)
                    ctx.scaleBy(x: 1 / sqrt(m.stretch), y: m.stretch)
                    ctx.draw(drawing.image, in: CGRect(x: -drawing.centre, y: 0, width: drawing.width, height: drawing.height))
                    if name == "ramen" || name == "eat" { foodProp(ctx, ramen: name == "ramen", phase: t) }
                    ctx.restoreGState()
                }
            }
            let url = resources.appendingPathComponent("whitemon-\(atlas.id).png")
            let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
            guard CGImageDestinationFinalize(dest) else { throw SpriteError.message("Cannot write \(url.path)") }
            print("Wrote \(url.lastPathComponent): \(count * atlas.rows.count) registered animation frames")
        }
    }

    /// Remove the lavender speed streak outside the flight pose. Flooding only from
    /// the exterior preserves the shell's enclosed blue markings and pastel shading.
    private static func cleanFlightTrail(_ image: CGImage) -> CGImage {
        let w = image.width, h = image.height
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        rgba.withUnsafeMutableBytes { bytes in
            let c = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8,
                              bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var visited = [Bool](repeating: false, count: w * h), queue: [Int] = []
        func add(_ p: Int) {
            guard !visited[p] else { return }
            visited[p] = true
            let a = Int(rgba[p * 4 + 3])
            let r = Int(rgba[p * 4]) * 255 / max(1, a)
            let g = Int(rgba[p * 4 + 1]) * 255 / max(1, a)
            let b = Int(rgba[p * 4 + 2]) * 255 / max(1, a)
            if a < 12 || (r > 100 && g > 75 && b > r + 15 && b > g + 25) { queue.append(p) }
        }
        for x in 0..<w { add(x); add((h - 1) * w + x) }
        for y in 0..<h { add(y * w); add(y * w + w - 1) }
        var head = 0
        while head < queue.count {
            let p = queue[head]; head += 1
            for c in 0..<4 { rgba[p * 4 + c] = 0 }
            let x = p % w, y = p / w
            if x > 0 { add(p - 1) }; if x + 1 < w { add(p + 1) }
            if y > 0 { add(p - w) }; if y + 1 < h { add(p + w) }
        }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: CGDataProvider(data: Data(rgba) as CFData)!, decode: nil,
                       shouldInterpolate: true, intent: .defaultIntent)!
    }

    private static func motion(_ name: String, t: Double, progress: Double) -> (x: CGFloat, y: CGFloat, angle: CGFloat, stretch: CGFloat) {
        let s = CGFloat(sin(t * 2 * .pi)), c = CGFloat(cos(t * 2 * .pi))
        let double = CGFloat(sin(t * 4 * .pi))
        let pulse = CGFloat(sin(progress * .pi))
        switch name {
        case "walk": return (0, 2 * (1 - c), 0.018 * s, 1 + 0.012 * double)
        case "run": return (0, 4 * (1 - c), 0.025 * s, 1 + 0.025 * double)
        case "climb": return (1.5 * s, 0, 0.016 * s, 1 + 0.015 * double)
        case "rise": return (0, 0, 0, 1 + 0.045 * pulse)
        case "fall": return (1.5 * s, 1 - c, 0.025 * s, 1 + 0.02 * s)
        case "land": return (0, 0, 0, 1 - 0.11 * pulse)
        case "fly": return (0, 4 * (1 - c), 0.035 * s, 1 + 0.025 * s)
        case "hover": return (0, 2 * (1 - c), 0.018 * s, 1 + 0.012 * s)
        case "bounce", "cheer": return (0, 4 * (1 - c), 0.018 * s, 1 - 0.025 * c)
        case "dance": return (3 * s, 3 * (1 - c), 0.065 * s, 1 + 0.018 * double)
        case "sway", "wave": return (1.2 * s, 0, 0.035 * s, 1 + 0.008 * c)
        case "look", "peek": return (2 * s, 0, 0.02 * s, 1 + 0.006 * c)
        case "shake", "giggle": return (1.4 * double, 1 - c, 0.012 * double, 1 + 0.016 * double)
        case "sob": return (0, 0, 0.012 * s, 1 - 0.022 * (1 - c))
        case "nod", "talk": return (0, 0, 0.01 * s, 1 + 0.02 * s)
        case "yawn": return (0, 0, 0, 1 + 0.06 * pulse)
        case "poke", "shock": return (-3 * pulse, 3 * pulse, -0.05 * pulse, 1 - 0.04 * pulse)
        case "hit": return (-5 * pulse, 0, -0.11 * pulse, 1 - 0.04 * pulse)
        case "dizzy": return (3 * s, 0, 0.08 * s, 1 + 0.008 * c)
        case "drag": return (0, 2 * (1 - c), 0.055 * s, 1 + 0.02 * c)
        case "eat", "sip", "tap": return (0, 0, 0.012 * s, 1 + 0.014 * double)
        case "wake", "recover": return (0, 0, 0, 1 + 0.012 * pulse)
        default: return (0, 0, 0.004 * s, 1 + 0.012 * s)
        }
    }

    /// Small original food props are drawn over the supplied neutral pose. The character
    /// remains the reference drawing; ramen never incorrectly shows the popcorn pose.
    private static func foodProp(_ ctx: CGContext, ramen: Bool, phase: Double) {
        ctx.saveGState()
        ctx.setLineWidth(2.5)
        ctx.setStrokeColor(CGColor(red: 0.14, green: 0.12, blue: 0.21, alpha: 1))
        if ramen {
            let bowl = CGMutablePath()
            bowl.move(to: CGPoint(x: -37, y: 60))
            bowl.addCurve(to: CGPoint(x: 37, y: 60), control1: CGPoint(x: -32, y: 10), control2: CGPoint(x: 32, y: 10))
            bowl.closeSubpath()
            ctx.addPath(bowl); ctx.setFillColor(CGColor(red: 0.92, green: 0.46, blue: 0.52, alpha: 1)); ctx.drawPath(using: .fillStroke)
            ctx.setFillColor(CGColor(red: 1, green: 0.86, blue: 0.53, alpha: 1))
            ctx.addEllipse(in: CGRect(x: -37, y: 52, width: 74, height: 16)); ctx.drawPath(using: .fillStroke)
            ctx.setStrokeColor(CGColor(red: 0.82, green: 0.59, blue: 0.23, alpha: 1))
            for i in 0..<5 {
                let x = CGFloat(i * 11 - 22)
                ctx.move(to: CGPoint(x: x, y: 56)); ctx.addCurve(to: CGPoint(x: x + 7, y: 63), control1: CGPoint(x: x-5, y: 67), control2: CGPoint(x: x+12, y: 52)); ctx.strokePath()
            }
            let lift = 3 * CGFloat(sin(phase * 2 * .pi))
            ctx.setStrokeColor(CGColor(red: 0.3, green: 0.18, blue: 0.18, alpha: 1))
            for y: CGFloat in [64, 69] { ctx.move(to: CGPoint(x: 9, y: y+lift)); ctx.addLine(to: CGPoint(x: 48, y: y+15+lift)); ctx.strokePath() }
        } else {
            let rice = CGMutablePath()
            rice.move(to: CGPoint(x: -25, y: 40)); rice.addQuadCurve(to: CGPoint(x: 0, y: 85), control: CGPoint(x: -17, y: 78))
            rice.addQuadCurve(to: CGPoint(x: 25, y: 40), control: CGPoint(x: 17, y: 78)); rice.closeSubpath()
            ctx.addPath(rice); ctx.setFillColor(CGColor(gray: 0.98, alpha: 1)); ctx.drawPath(using: .fillStroke)
            ctx.setFillColor(CGColor(red: 0.17, green: 0.27, blue: 0.22, alpha: 1)); ctx.fill(CGRect(x: -9, y: 40, width: 18, height: 22))
        }
        ctx.restoreGState()
    }
}
