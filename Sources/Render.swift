import AppKit

/// Borderless, transparent, always-on-all-Spaces window that never takes focus.
final class PetWindow: NSWindow {
    let petView: PetView

    init(pet: Pet) {
        petView = PetView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        super.init(contentRect: CGRect(x: 0, y: 0, width: 300, height: 300), styleMask: [.borderless],
                   backing: .buffered, defer: false)
        petView.pet = pet
        contentView = petView
        configureOverlay(self)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

func configureOverlay(_ w: NSWindow) {
    w.isOpaque = false
    w.backgroundColor = .clear
    w.hasShadow = false
    w.level = Settings.shared.alwaysOnTop ? .floating : .normal
    w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    w.ignoresMouseEvents = true
    w.isReleasedWhenClosed = false
    w.animationBehavior = .none
}

final class PetView: NSView {
    weak var pet: Pet?
    var lastSignature: RenderSignature?

    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let pet, let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        PetRenderer.draw(pet, in: ctx)
    }

    override func mouseDown(with event: NSEvent) { pet?.mouseDown(at: NSEvent.mouseLocation) }
    override func mouseDragged(with event: NSEvent) { pet?.mouseDragged(to: NSEvent.mouseLocation) }
    override func mouseUp(with event: NSEvent) { pet?.mouseUp(at: NSEvent.mouseLocation, clickCount: event.clickCount) }

    override func rightMouseDown(with event: NSEvent) {
        guard let pet, let manager = pet.manager else { return }
        NSMenu.popUpContextMenu(manager.menu(for: pet), with: event, for: self)
    }

    override func scrollWheel(with event: NSEvent) {
        let dy = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.25 : 2)
        pet?.scrolled(dy: dy, resize: event.modifierFlags.contains(.option))
    }
}

struct RenderSignature: Equatable {
    var frame: ObjectIdentifier
    var transform: CGAffineTransform
    var bubble: String?
    var bubbleAlpha: Int
}

enum PetRenderer {
    static let ink = NSColor(calibratedRed: 0.24, green: 0.15, blue: 0.23, alpha: 1)

    static func signature(_ pet: Pet) -> RenderSignature {
        let (t, _, f) = pet.spriteGeometry()
        let a = pet.bubble.map { Int(min(1, $0.life / 0.3, ($0.maxLife - $0.life) / 0.12) * 20) } ?? 0
        return RenderSignature(frame: ObjectIdentifier(f), transform: t, bubble: pet.bubble?.text, bubbleAlpha: a)
    }

    static func draw(_ pet: Pet, in ctx: CGContext) {
        ctx.interpolationQuality = .high
        let (t, rect, f) = pet.spriteGeometry()
        ctx.saveGState()
        ctx.concatenate(t)
        ctx.draw(f.image, in: rect)
        ctx.restoreGState()
        drawParticles(pet, ctx)
        drawBubble(pet, ctx)
    }

    private static let fallbackGlyphs: [String: String] = [
        "heart": "♥", "heartLight": "♥", "heartSmall": "♥", "sparkle": "✦", "sparkleSmall": "✦", "starSmall": "★",
        "zz": "z", "anger": "💢", "sweat": "💧", "note": "♪", "swirl": "@", "smoke": "☁︎",
    ]

    private static func drawParticles(_ pet: Pet, _ ctx: CGContext) {
        for p in pet.particles {
            let age = p.maxLife - p.life
            let alpha = max(0, min(1, age / 0.15, p.life / (p.maxLife * 0.45)))
            let pop = CGFloat(min(1, 0.55 + age / 0.18 * 0.45))
            let wig = p.wiggle * sin(CGFloat(age) * 6)
            let c = CGPoint(x: pet.footLocal.x + p.pos.x + wig, y: pet.footLocal.y + p.pos.y)
            ctx.saveGState()
            ctx.setAlpha(CGFloat(alpha))
            ctx.translateBy(x: c.x, y: c.y)
            if p.angle != 0 { ctx.rotate(by: p.angle) }
            ctx.scaleBy(x: pop, y: pop)
            if p.effect == "puff" {
                // Soft dust cloud, drawn rather than taken from the sheet.
                let r = p.size / 2
                NSColor(calibratedWhite: 0.97, alpha: 0.85).setFill()
                NSColor(calibratedWhite: 0.55, alpha: 0.5).setStroke()
                for (dx, dy, k) in [(-0.45, 0.0, 0.7), (0.0, 0.15, 1.0), (0.45, 0.0, 0.75)] as [(CGFloat, CGFloat, CGFloat)] {
                    let c = NSBezierPath(ovalIn: CGRect(x: dx * r - r * k / 2, y: dy * r - r * k / 2, width: r * k, height: r * k))
                    c.lineWidth = 1
                    c.stroke()
                    c.fill()
                }
            } else if p.effect == "swirl" {
                // Dizzy spiral, drawn (the sheet's swirl is dark grey and reads as a smudge).
                let r = p.size / 2
                let path = NSBezierPath()
                let turns: CGFloat = 2.3, steps = 60
                for i in 0...steps {
                    let t = CGFloat(i) / CGFloat(steps)
                    let a = t * turns * 2 * .pi
                    let pt = CGPoint(x: cos(a) * r * t, y: sin(a) * r * t * 0.8)
                    if i == 0 { path.move(to: pt) } else { path.line(to: pt) }
                }
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                NSColor(calibratedWhite: 1, alpha: 0.9).setStroke()
                path.lineWidth = max(2.5, r * 0.22)
                path.stroke()
                NSColor(calibratedRed: 0.55, green: 0.35, blue: 0.85, alpha: 1).setStroke()
                path.lineWidth = max(1.2, r * 0.11)
                path.stroke()
            } else if let name = p.effect, let fx = pet.lib.effects[name] {
                let h = p.size
                let w = h * CGFloat(fx.width) / CGFloat(fx.height)
                ctx.draw(fx.image, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
            } else {
                let glyph = p.text ?? fallbackGlyphs[p.effect ?? ""] ?? "✦"
                let s = NSAttributedString(string: glyph, attributes: [
                    .font: NSFont.systemFont(ofSize: p.size, weight: .bold),
                    .foregroundColor: NSColor.systemPink,
                ])
                let sz = s.size()
                s.draw(at: CGPoint(x: -sz.width / 2, y: -sz.height / 2))
            }
            ctx.restoreGState()
        }
    }

    private static func drawBubble(_ pet: Pet, _ ctx: CGContext) {
        guard let b = pet.bubble, !b.text.isEmpty else { return }
        let r = pet.bubbleRect()
        let alpha = CGFloat(max(0, min(1, b.life / 0.3, (b.maxLife - b.life) / 0.12)))
        ctx.saveGState()
        ctx.setAlpha(alpha)
        let tipX = clamp(pet.footLocal.x + pet.offset.x, r.minX + 14, r.maxX - 14)
        let tail = NSBezierPath()
        tail.move(to: CGPoint(x: tipX - 7, y: r.minY + 2))
        tail.line(to: CGPoint(x: tipX - 2, y: r.minY - 8))
        tail.line(to: CGPoint(x: tipX + 7, y: r.minY + 2))
        tail.close()
        let body = NSBezierPath(roundedRect: r, xRadius: 11, yRadius: 11)
        ink.setStroke()
        body.lineWidth = 3
        tail.lineWidth = 3
        body.stroke()
        tail.stroke()
        NSColor(calibratedWhite: 1, alpha: 0.97).setFill()
        body.fill()
        tail.fill()
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        (b.text as NSString).draw(with: r.insetBy(dx: 10, dy: 6), options: [.usesLineFragmentOrigin],
                                  attributes: [.font: Pet.bubbleFont, .foregroundColor: ink, .paragraphStyle: para])
        ctx.restoreGState()
    }
}
