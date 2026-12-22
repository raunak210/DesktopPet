import AppKit

/// A snack or a ball: a tiny physics object in its own window that the user can drag and throw.
final class Toy {
    enum Kind { case food, ball }
    let kind: Kind
    let glyph: String
    let size: CGFloat
    var pos: CGPoint              // bottom-centre, global points
    var vel = CGVector.zero
    var angle: CGFloat = 0
    var onGround = false
    var platform: CGWindowID?
    var platformFrame: CGRect?
    let born = now
    var lastTouched = now
    weak var claimedBy: Pet?
    var removed = false
    var pressing = false
    var dragging = false
    var pressStart = CGPoint.zero
    var grabOffset = CGPoint.zero
    var samples: [(TimeInterval, CGPoint)] = []
    var window: NSWindow!
    weak var manager: ToyManager?

    init(kind: Kind, glyph: String, size: CGFloat, at p: CGPoint) {
        self.kind = kind
        self.glyph = glyph
        self.size = size
        self.pos = p
        let side = size * 1.5
        let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: side, height: side), styleMask: [.borderless],
                         backing: .buffered, defer: false)
        configureOverlay(w)
        w.ignoresMouseEvents = false
        let v = ToyView(frame: CGRect(x: 0, y: 0, width: side, height: side))
        v.toy = self
        w.contentView = v
        window = w
        sync()
    }

    var side: CGFloat { size * 1.5 }

    func sync() {
        let o = CGPoint(x: (pos.x - side / 2).rounded(), y: (pos.y - size * 0.25).rounded())
        if window.frame.origin != o { window.setFrameOrigin(o) }
        window.contentView?.needsDisplay = true
    }
}

final class ToyView: NSView {
    weak var toy: Toy?
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let toy, let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        let s = NSAttributedString(string: toy.glyph, attributes: [.font: NSFont.systemFont(ofSize: toy.size * 0.85)])
        let sz = s.size()
        let c = CGPoint(x: bounds.midX, y: toy.size * 0.25 + toy.size / 2)
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: toy.angle)
        s.draw(at: CGPoint(x: -sz.width / 2, y: -sz.height / 2))
        ctx.restoreGState()
    }

    override func mouseDown(with event: NSEvent) {
        guard let toy else { return }
        if event.clickCount >= 2 { toy.manager?.remove(toy); return }
        let m = NSEvent.mouseLocation
        toy.pressing = true
        toy.pressStart = m
        toy.grabOffset = toy.pos - m
        toy.samples = [(now, m)]
    }

    override func mouseDragged(with event: NSEvent) {
        guard let toy, toy.pressing else { return }
        let m = NSEvent.mouseLocation
        if !toy.dragging && m.distance(to: toy.pressStart) > 3 {
            toy.dragging = true
            toy.onGround = false
            toy.platform = nil
            toy.claimedBy = nil
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let toy else { return }
        toy.pressing = false
        if toy.dragging { toy.manager?.release(toy) }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let toy else { return }
        let menu = NSMenu()
        menu.add(toy.kind == .ball ? "Put Ball Away" : "Remove Snack") { [weak toy] in
            if let toy { toy.manager?.remove(toy) }
        }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
}

final class ToyManager {
    private(set) var toys: [Toy] = []
    static let foods = ["🍎", "🍙", "🍪", "🍰", "🍓", "🍡", "🍩", "🧁", "🍑", "🍣"]

    var ball: Toy? { toys.first { $0.kind == .ball && !$0.removed } }
    var hasMovers: Bool { toys.contains { !$0.onGround || $0.dragging || abs($0.vel.dx) > 1 } }

    func spawnFood(_ glyph: String? = nil, near p: CGPoint) {
        let vf = World.shared.screenFrame(containing: p)
        let x = clamp(p.x + CGFloat(rnd(-260...260)), vf.minX + 40, vf.maxX - 40)
        let size = CGFloat(Settings.shared.size) * 0.3
        add(Toy(kind: .food, glyph: glyph ?? ToyManager.foods.randomElement()!, size: size, at: CGPoint(x: x, y: vf.maxY - size * 1.4)))
    }

    func spawnBall(near p: CGPoint) {
        if let b = ball { remove(b) }
        let vf = World.shared.screenFrame(containing: p)
        let x = clamp(p.x + CGFloat(rnd(-200...200)), vf.minX + 40, vf.maxX - 40)
        let size = CGFloat(Settings.shared.size) * 0.3
        let t = Toy(kind: .ball, glyph: ["⚽️", "🏀", "🎾", "🏐"].randomElement()!, size: size, at: CGPoint(x: x, y: vf.maxY - size * 1.4))
        t.vel = CGVector(dx: CGFloat(rnd(-250...250)), dy: 0)
        add(t)
    }

    private func add(_ t: Toy) {
        t.manager = self
        toys.append(t)
        t.window.orderFrontRegardless()
    }

    func remove(_ t: Toy) {
        t.removed = true
        t.window.orderOut(nil)
        toys.removeAll { $0 === t }
    }

    func removeAll() { toys.forEach(remove) }

    func setVisible(_ v: Bool) { toys.forEach { v ? $0.window.orderFrontRegardless() : $0.window.orderOut(nil) } }

    func nearestFood(for pet: Pet) -> Toy? {
        toys.filter { $0.kind == .food && !$0.removed && !$0.dragging && ($0.claimedBy == nil || $0.claimedBy === pet) }
            .min { abs($0.pos.x - pet.pos.x) < abs($1.pos.x - pet.pos.x) }
    }

    func release(_ t: Toy) {
        t.dragging = false
        guard let first = t.samples.first, let last = t.samples.last, last.0 - first.0 > 0.005 else { return }
        let dt = CGFloat(last.0 - first.0)
        var v = CGVector(dx: (last.1.x - first.1.x) / dt, dy: (last.1.y - first.1.y) / dt)
        let sp = hypot(v.dx, v.dy)
        if sp > 2600 { v.dx *= 2600 / sp; v.dy *= 2600 / sp }
        t.vel = v
        t.lastTouched = now
    }

    func update(dt: Double) {
        let g = Physics.gravity
        let useWindows = Settings.shared.walkOnWindows
        for t in toys {
            if t.dragging {
                let m = NSEvent.mouseLocation
                t.pos = m + t.grabOffset
                let tt = now
                t.samples.append((tt, m))
                t.samples.removeAll { tt - $0.0 > 0.1 }
                t.lastTouched = tt
                t.sync()
                continue
            }
            let r = t.size / 2
            if t.onGround {
                if let id = t.platform {
                    if let f = World.shared.frame(of: id) {
                        if let old = t.platformFrame { t.pos.x += f.minX - old.minX; t.pos.y += f.maxY - old.maxY }
                        t.platformFrame = f
                    } else { t.onGround = false; t.platform = nil }
                }
                if t.kind == .ball && abs(t.vel.dx) > 0 {
                    let nx = t.pos.x + t.vel.dx * CGFloat(dt)
                    if !World.shared.isOpen(CGPoint(x: nx + (t.vel.dx > 0 ? r : -r), y: t.pos.y + r)) {
                        t.vel.dx = -t.vel.dx * 0.6
                    } else {
                        t.pos.x = nx
                    }
                    t.angle -= t.vel.dx * CGFloat(dt) / r
                    t.vel.dx *= CGFloat(pow(0.35, dt))
                    if abs(t.vel.dx) < 6 { t.vel.dx = 0 }
                }
                let gr = World.shared.ground(x: t.pos.x, below: t.pos.y + 1, clearance: 20, useWindows: useWindows)
                if gr == nil || gr!.y < t.pos.y - 1 { t.onGround = false; t.platform = nil }
            } else {
                let prevY = t.pos.y
                t.vel.dy -= g * CGFloat(dt)
                var nx = t.pos.x + t.vel.dx * CGFloat(dt)
                let vf = World.shared.screenFrame(containing: t.pos)
                if !World.shared.isOpen(CGPoint(x: nx + (t.vel.dx > 0 ? r : -r), y: clamp(t.pos.y + r, vf.minY + 1, vf.maxY - 1))) {
                    t.vel.dx = -t.vel.dx * 0.65
                    nx = t.pos.x
                }
                t.pos.x = nx
                t.pos.y += t.vel.dy * CGFloat(dt)
                if t.pos.y + t.size > vf.maxY && t.vel.dy > 0 { t.vel.dy = -t.vel.dy * 0.5; t.pos.y = vf.maxY - t.size }
                if t.kind == .ball { t.angle -= t.vel.dx * CGFloat(dt) / r }
                if t.vel.dy <= 0 {
                    var gr = World.shared.ground(x: t.pos.x, below: prevY, clearance: 20, useWindows: useWindows)
                    if gr == nil, let f = World.shared.visibleFrames.first(where: { $0.minX <= t.pos.x && t.pos.x <= $0.maxX && t.pos.y < $0.minY }) {
                        gr = (f.minY, nil)
                    }
                    if let gr, t.pos.y <= gr.y {
                        t.pos.y = gr.y
                        let impact = -t.vel.dy
                        if t.kind == .ball && impact > 260 {
                            t.vel.dy = impact * 0.62
                            t.vel.dx *= 0.88
                        } else {
                            t.vel.dy = 0
                            if t.kind == .food { t.vel.dx = 0 }
                            t.onGround = true
                            t.platform = gr.window
                            t.platformFrame = gr.window.flatMap { World.shared.frame(of: $0) }
                        }
                    }
                }
                let lowest = World.shared.visibleFrames.map(\.minY).min() ?? 0
                if t.pos.y < lowest - 300 { remove(t); continue }
            }
            t.sync()
            // Tidy up forgotten toys.
            if t.kind == .ball && now - t.lastTouched > 150 { remove(t) }
            if t.kind == .food && now - t.born > 900 { remove(t) }
        }
    }
}
