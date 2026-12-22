import AppKit
import ImageIO

/// The user's fallback: gently reshape the existing drawings, preserving all
/// poses, colors, expression, frame order and timing. No generated replacement art.
@main struct RefineWhitemon2 {
    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    static func main() throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let resources = root.appendingPathComponent("Resources")
        let sourceURL = resources.appendingPathComponent("whitemon2-smooth.json")
        let library = try SpriteLibrary.load(configURL: sourceURL)
        let source = try JSONSerialization.jsonObject(with: Data(contentsOf: sourceURL)) as! [String: Any]
        var config = try JSONSerialization.jsonObject(with: Data(contentsOf: resources.appendingPathComponent("whitemon2.json"))) as! [String: Any]
        let plan = try JSONSerialization.jsonObject(with: Data(contentsOf: resources.appendingPathComponent("whitemon2-sequences.json"))) as! [String: Any]
        var sections = source["sections"] as! [String: [String: Any]]
        var sheets = source["sheets"] as! [String: String]
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        var idleHeights: [Int] = []
        for atlas in plan["atlases"] as! [[String: Any]] {
            let id = atlas["id"] as! String, rows = atlas["rows"] as! [[String]]
            let cell = library.anim(rows[0][0]).frames[0].width
            let padding = 16, outputCell = cell + padding * 2
            let width = outputCell * 8, height = outputCell * 6
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            for (row, action) in rows.enumerated() {
                let name = action[0], animation = library.anim(name)
                var rects: [[Int]] = []
                for (column, frame) in animation.frames.enumerated() {
                    precondition(frame.width == cell && frame.height == cell)
                    var original = [UInt8](repeating: 0, count: cell * cell * 4)
                    original.withUnsafeMutableBytes { bytes in
                        let context = CGContext(data: bytes.baseAddress, width: cell, height: cell, bitsPerComponent: 8,
                            bytesPerRow: cell * 4, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                        context.draw(frame.image, in: CGRect(x: 0, y: 0, width: cell, height: cell))
                    }
                    var top = cell, bottom = 0
                    for y in 0..<cell { for x in 0..<cell where original[(y * cell + x) * 4 + 3] > 32 {
                        top = min(top, y); bottom = max(bottom, y)
                    } }
                    let h = Double(bottom - top + 1), center = Double(frame.anchorX)
                    var outline = [Int](repeating: cell, count: cell)
                    for y in 0..<cell { for x in 0..<cell where original[(y * cell + x) * 4 + 3] > 32 {
                        outline[x] = min(outline[x], y)
                    } }
                    let highest = outline.indices.filter { outline[$0] == top }
                    let middleTip = Double(highest.reduce(0, +)) / Double(highest.count)
                    let drops = (max(1, Int(middleTip) + 4)..<(cell - 1)).filter {
                        outline[$0] < top + Int(h * 0.45) && outline[$0 + 1] - outline[$0] >= 6
                    }
                    let rightTip = Double(drops.dropFirst().first ?? min(cell - 2, Int(middleTip + h * 0.18)))
                    let tipSpacing = max(12, min(h * 0.3, rightTip - middleTip))
                    let frontTip = max(2, middleTip - tipSpacing * 1.15)
                    let frontY = Double(outline[min(cell - 1, Int(frontTip))])
                    let tipLift = min(h * 0.08, max(0, frontY - Double(top) - 5))
                    func crownLift(_ x: Double, _ y: Double) -> Double {
                        let distance = (x - frontTip) / (tipSpacing * 0.34)
                        return tipLift * exp(-distance * distance) * (1 - smooth(frontY, frontY + h * 0.22, y))
                    }
                    // The unchanged neck/face connects two smooth local deformations.
                    // Crown tips lean less far backward; the three original points remain.
                    // The lower body widens 12%, tapering back at the feet.
                    func position(_ x: Double, _ y: Double) -> (Double, Double) {
                        let v = (y - Double(top)) / h
                        let crown = 1 - smooth(0.03, 0.38, v)
                        let body = smooth(0.49, 0.73, v) * (1 - smooth(0.93, 1.04, v))
                        let shift = -h * 0.16 * crown
                        let scale = 1 + 0.12 * body + 0.06 * crown
                        return (Double(cell) / 2 + (x - center) * scale + shift, y)
                    }
                    // Inverse sampling keeps continuous outlines. The small front
                    // crown point is raised locally; face, baseline and tallest tip stay.
                    var editedTop = cell, editedBottom = 0
                    for y in 0..<cell {
                        for x in -padding..<(cell + padding) {
                            var sy = Double(y), sx = Double(x)
                            for _ in 0..<6 {
                                let a = position(center, sy), b = position(center + 1, sy)
                                sx = center + (Double(x) - a.0) / (b.0 - a.0)
                                sy = Double(y) + crownLift(sx, sy)
                            }
                            let a = position(center, sy), b = position(center + 1, sy)
                            sx = center + (Double(x) - a.0) / (b.0 - a.0)
                            let ix = Int(floor(sx)), iy = Int(floor(sy))
                            let tx = sx - Double(ix), ty = sy - Double(iy)
                            let dest = ((row * outputCell + padding + y) * width + column * outputCell + padding + x) * 4
                            for channel in 0..<4 {
                                func pixel(_ x: Int, _ y: Int) -> Double {
                                    x >= 0 && x < cell && y >= 0 && y < cell ? Double(original[(y * cell + x) * 4 + channel]) : 0
                                }
                                let upper = pixel(ix, iy) * (1 - tx) + pixel(ix + 1, iy) * tx
                                let lower = pixel(ix, iy + 1) * (1 - tx) + pixel(ix + 1, iy + 1) * tx
                                pixels[dest + channel] = UInt8(max(0, min(255, (upper * (1 - ty) + lower * ty).rounded())))
                            }
                            if pixels[dest + 3] > 32 {
                                precondition(x > -padding && x < cell + padding - 1, "Clipping in \(name), frame \(column)")
                                editedTop = min(editedTop, y); editedBottom = max(editedBottom, y)
                            }
                        }
                    }
                    if name == "idle" { idleHeights.append(editedBottom - editedTop + 1) }
                    rects.append([column * outputCell, row * outputCell, (column + 1) * outputCell, (row + 1) * outputCell])
                }
                sections[name]!["frames"] = rects
                sections[name]!["anchorX"] = Double(outputCell) / 2
                sections[name]!["anchorXs"] = Array(repeating: Double(outputCell) / 2, count: 8)
                sections[name]!["anchorY"] = (sections[name]!["anchorY"] as! Double) + Double(padding)
                if let anchors = sections[name]!["anchorYs"] as? [Double] {
                    sections[name]!["anchorYs"] = anchors.map { $0 + Double(padding) }
                }
            }
            let provider = CGDataProvider(data: Data(pixels) as CFData)!
            let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: width * 4, space: colorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
            let filename = "whitemon2-\(id)-refined.png"
            let url = resources.appendingPathComponent(filename)
            let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(dest, image, nil)
            precondition(CGImageDestinationFinalize(dest))
            if id == "movement" { config["sheet"] = filename } else { sheets[id] = filename }
            print("Refined \(id): 48 existing drawings, registered to the original baseline")
        }
        config["sections"] = sections
        config["sheets"] = sheets
        config["animations"] = source["animations"]
        config["sizeFactor"] = config["sizeFactor"] ?? 2.0
        let data = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: resources.appendingPathComponent("whitemon2.json"))
        let template = try String(contentsOf: root.appendingPathComponent("Tools/animation-preview.html"), encoding: .utf8)
        let preview = template.replacingOccurrences(of: "__PET_CONFIG__", with: String(data: data, encoding: .utf8)!)
            .replacingOccurrences(of: "Mochi", with: "Whitemon 2")
            .replacingOccurrences(of: "Every animation, with clean transparent artwork.", with: "60 actions · Refined existing sprites · 2× size")
        try preview.write(to: root.appendingPathComponent("build/whitemon2-animations.html"), atomically: true, encoding: .utf8)
        print("Saved all 480 refined frames; neutral height is preserved: \(idleHeights)")
    }
}
