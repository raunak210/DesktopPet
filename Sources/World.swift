import AppKit

/// The pet's physical world: screen floors and walls, plus the tops of other apps'
/// windows as platforms. Window bounds come from CGWindowList, which needs no
/// Screen Recording permission (only window *titles* would).
final class World {
    static let shared = World()

    struct Win {
        let id: CGWindowID
        let frame: CGRect   // AppKit global coordinates (y up)
    }

    private(set) var windows: [Win] = []   // front to back
    private var lastRefresh: TimeInterval = 0
    private let myPID = ProcessInfo.processInfo.processIdentifier

    /// Tests can supply a fixed desktop when running without a logged-in screen.
    var screenFrames: () -> [CGRect] = { NSScreen.screens.map(\.visibleFrame) }
    var visibleFrames: [CGRect] { screenFrames() }
    private var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    private func toAppKit(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    func refresh(force: Bool = false) {
        let t = now
        guard force || t - lastRefresh > 0.5 else { return }
        lastRefresh = t
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { windows = []; return }
        windows = info.compactMap { d in
            guard (d[kCGWindowLayer as String] as? Int) == 0,
                  let pid = d[kCGWindowOwnerPID as String] as? Int32, pid != myPID,
                  let num = d[kCGWindowNumber as String] as? Int,
                  let bd = d[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bd) else { return nil }
            if let a = d[kCGWindowAlpha as String] as? Double, a < 0.2 { return nil }
            guard r.width >= 140, r.height >= 80 else { return nil }
            return Win(id: CGWindowID(num), frame: toAppKit(r))
        }
    }

    /// Current frame of one window (cheap; used every tick while riding on it).
    func frame(of id: CGWindowID) -> CGRect? {
        var values: [UnsafeRawPointer?] = [UnsafeRawPointer(bitPattern: UInt(id))]
        guard let arr = CFArrayCreate(nil, &values, 1, nil),
              let desc = CGWindowListCreateDescriptionFromArray(arr) as? [[String: Any]],
              let d = desc.first,
              (d[kCGWindowIsOnscreen as String] as? Bool) ?? false,
              let bd = d[kCGWindowBounds as String] as? NSDictionary,
              let r = CGRect(dictionaryRepresentation: bd) else { return nil }
        return toAppKit(r)
    }

    /// True if a window in front of `id` covers `p`.
    func isOccluded(_ p: CGPoint, behind id: CGWindowID) -> Bool {
        for w in windows {
            if w.id == id { return false }
            if w.frame.contains(p) { return true }
        }
        return false
    }

    /// The highest surface at or below `y` under `x`: a screen floor or the top edge of a
    /// visible window. `clearance` is the headroom the pet needs above a window top.
    func ground(x: CGFloat, below y: CGFloat, clearance: CGFloat, useWindows: Bool) -> (y: CGFloat, window: CGWindowID?)? {
        var best: (y: CGFloat, window: CGWindowID?)?
        let frames = visibleFrames
        for vf in frames where x >= vf.minX && x <= vf.maxX && vf.minY <= y + 0.5 {
            if best == nil || vf.minY > best!.y { best = (vf.minY, nil) }
        }
        guard useWindows else { return best }
        for (i, w) in windows.enumerated() {
            let top = w.frame.maxY
            guard x >= w.frame.minX + 8, x <= w.frame.maxX - 8, top <= y + 0.5 else { continue }
            if let b = best, top <= b.y { continue }
            // Needs headroom inside a screen (skips maximised windows under the menu bar).
            guard frames.contains(where: { $0.minX <= x && x <= $0.maxX && $0.minY < top && top + clearance <= $0.maxY })
            else { continue }
            let probe = CGPoint(x: x, y: top + 3)
            if windows[..<i].contains(where: { $0.frame.contains(probe) }) { continue }
            best = (top, w.id)
        }
        return best
    }

    /// Whether a point is on some screen's usable area (used for walls).
    func isOpen(_ p: CGPoint) -> Bool { visibleFrames.contains { $0.contains(p) } }

    func screenFrame(containing p: CGPoint) -> CGRect {
        if let f = visibleFrames.first(where: { $0.contains(p) }) { return f }
        // Nearest screen.
        return visibleFrames.min { a, b in
            hypot(a.midX - p.x, a.midY - p.y) < hypot(b.midX - p.x, b.midY - p.y)
        } ?? NSScreen.main?.visibleFrame ?? .zero
    }

    /// Window tops the pet could jump onto from `p` (above it, within reach horizontally).
    func platformsAbove(_ p: CGPoint, maxRise: CGFloat, maxReach: CGFloat, clearance: CGFloat) -> [(x: CGFloat, y: CGFloat)] {
        var out: [(CGFloat, CGFloat)] = []
        for w in windows {
            let top = w.frame.maxY
            let rise = top - p.y
            guard rise > 30, rise < maxRise else { continue }
            let tx = clamp(p.x, w.frame.minX + 40, w.frame.maxX - 40)
            guard abs(tx - p.x) < maxReach, w.frame.width > 120 else { continue }
            if let g = ground(x: tx, below: top + 1, clearance: clearance, useWindows: true), g.window == w.id {
                out.append((tx, top))
            }
        }
        return out
    }
}
