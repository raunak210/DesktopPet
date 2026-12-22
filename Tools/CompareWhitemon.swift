import AppKit
import ImageIO

@main struct CompareWhitemon {
    static func main() throws {
        let models = [("Whitemon 1 · 1×", "whitemon.json"),
                      ("Whitemon 2 · 1.2×", "whitemon2.json"),
                      ("Whitemon 3 · 1.2×", "whitemon3.json")]
        let ctx = CGContext(data: nil, width: 960, height: 680, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        ctx.setFillColor(CGColor(red: 0.92, green: 0.95, blue: 0.98, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 960, height: 680))
        for (column, model) in models.enumerated() {
            let library = try SpriteLibrary.load(configURL: URL(fileURLWithPath: "Resources/\(model.1)"))
            let x = CGFloat(column * 320 + 160)
            (model.0 as NSString).draw(at: CGPoint(x: x - 130, y: 640), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 16)])
            for (row, name) in ["idle", "run"].enumerated() {
                let frame = library.anim(name).frames[0]
                let base = CGFloat(365 - row * 300), scale = 110 * library.sizeFactor / library.baseHeight * frame.scale
                ctx.setStrokeColor(CGColor(red: 0.65, green: 0.73, blue: 0.78, alpha: 1))
                ctx.move(to: CGPoint(x: x - 145, y: base)); ctx.addLine(to: CGPoint(x: x + 145, y: base)); ctx.strokePath()
                ctx.draw(frame.image, in: CGRect(x: x - frame.anchorX * scale, y: base - frame.anchorY * scale,
                    width: CGFloat(frame.width) * scale, height: CGFloat(frame.height) * scale))
                (name as NSString).draw(at: CGPoint(x: x - 18, y: base - 28), withAttributes: [.font: NSFont.systemFont(ofSize: 13)])
            }
        }
        let url = URL(fileURLWithPath: "build/whitemon-evolution-stages.png")
        let output = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(output, ctx.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(output))
        print("Wrote \(url.path)")
    }
}
