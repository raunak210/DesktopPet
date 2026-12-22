import AppKit

/// `--selftest`: drives the real app through every interaction and logs what the pet does.
/// Doesn't touch saved data (uses its own UserDefaults suite is not possible for the shared
/// defaults, so it restores the pet list it found when it finishes).
enum SelfTest {
    static func run() {
        let m = PetManager.shared
        let savedPets = UserDefaults.standard.data(forKey: "pets")
        var lastLine = ""
        let start = now
        let logger = Timer(timeInterval: 0.25, repeats: true) { _ in
            let line = m.pets.map { p in
                "\(p.name):\(p.state.rawValue)/\(p.anim.name)\(p.onGround ? "" : "~")" + (p.bubble.map { " \"\($0.text)\"" } ?? "")
            }.joined(separator: "  ")
            if line != lastLine { print(String(format: "%6.2f  ", now - start) + line); lastLine = line }
        }
        RunLoop.main.add(logger, forMode: .common)

        func pet() -> Pet { m.pets[0] }
        func head(_ p: Pet) -> CGPoint {
            // A point on the sprite's head, in global coordinates.
            CGPoint(x: p.pos.x, y: p.pos.y + p.spriteHeight * 0.85)
        }
        let steps: [(Double, String, () -> Void)] = [
            (3, "poke body", { let p = pet(); p.clicked(at: CGPoint(x: p.pos.x, y: p.pos.y + 15), count: 1) }),
            (5, "pat head", { let p = pet(); p.clicked(at: head(p), count: 1) }),
            (7, "double-click", { let p = pet(); p.clicked(at: head(p), count: 2) }),
            (9, "stroke/pet", { pet().petted() }),
            (11, "tickle", { for _ in 0..<5 { pet().scrolled(dy: 5, resize: false) } }),
            (13, "rapid clicks", { let p = pet(); for _ in 0..<7 { p.clicked(at: CGPoint(x: p.pos.x, y: p.pos.y + 15), count: 1) } }),
            (16, "feed", { m.toys.spawnFood("🍙", near: pet().pos) }),
            (16.1, "decide", { pet().decide() }),
            (24, "ball", { m.toys.spawnBall(near: pet().pos) }),
            (24.1, "decide", { pet().decide() }),
            (32, "ball away", { if let b = m.toys.ball { m.toys.remove(b) } ; pet().decide() }),
            (33, "throw hard", { let p = pet(); p.setState(.dragged); p.onGround = false
                                 p.pos.y += 200; p.vel = CGVector(dx: 1800, dy: 900); p.thrown = true; p.setState(.air) }),
            (38, "climb wall", { pet().climbNearestWall() }),
            (50, "peekaboo", { pet().peekNearestEdge() }),
            (60, "dance", { pet().dance() }),
            (64, "sleep", { pet().goToSleep() }),
            (69, "wake by click", { let p = pet(); p.clicked(at: head(p), count: 1) }),
            (73, "knock out", { pet().knockOut(line: "test") }),
            (78, "come here", { pet().comeHere() }),
            (82, "summon blonde girl", { m.summon(.blondeGirl) }),
            (92, "follow cursor on", { Settings.shared.followCursor = true; pet().decide() }),
            (96, "follow cursor off", { Settings.shared.followCursor = false }),
            (97, "resize", { Settings.shared.size = 150 }),
            (99, "resize back", { Settings.shared.size = 110 }),
            (100, "jump onto window/autonomous", { pet().decide() }),
            (104, "fly around", { let p = pet(); p.whenGrounded { p.startFlying(.roam, legs: 3) }; where_(p) }),
            (108, "click while flying", { let p = pet(); p.clicked(at: head(p), count: 1); where_(p) }),
            (111, "pet while flying", { pet().petted() }),
            (113, "come here while flying", { let p = pet(); p.comeHere(); where_(p) }),
            (119, "land now", { let p = pet(); p.landSoon(); where_(p) }),
            (125, "activity: gaming", { let p = pet(); p.whenGrounded { p.startActivity(Activity.all[0], duration: 5) }; where_(p) }),
            (131, "fly, then queue an activity", { let p = pet(); p.whenGrounded { p.startFlying(.roam, legs: 2) } }),
            (133, "queue reading", { let p = pet(); p.whenGrounded { p.startActivity(Activity.all[1], duration: 4) }; where_(p) }),
            (145, "nap while flying", { let p = pet(); p.startFlying(.roam); p.goToSleep() }),
        ]
        func where_(_ p: Pet) {
            print(String(format: "        at (%.0f, %.0f) state %@ target (%.0f, %.0f) ground? %@", p.pos.x, p.pos.y, p.state.rawValue,
                         p.flyTarget.x, p.flyTarget.y, p.onGround ? "yes" : "no"))
        }
        for (t, name, act) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { print(String(format: "%6.2f  >>> %@", now - start, name)); act() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 160) {
            print("SELFTEST DONE: \(m.pets.count) pets, toys: \(m.toys.toys.count)")
            if let savedPets { UserDefaults.standard.set(savedPets, forKey: "pets") } else { UserDefaults.standard.removeObject(forKey: "pets") }
            exit(0)
        }
    }
}
