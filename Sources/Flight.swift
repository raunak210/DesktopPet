import AppKit

/// What she is doing while airborne under her own power.
enum FlyMode {
    case roam      // drift between random spots anywhere on screen
    case cursor    // fly over to the pointer and hover beside it
    case land      // head for a floor or window top and touch down
}

extension Lines {
    static let takeOff = ["Up we go~", "Wheee, I can fly!", "✨ Flying time ✨", "To the sky!", "Look, I'm flying!"]
    static let flying = ["The view is nice up here!", "Wheee~", "Hehe ♪", "So high!", "Weee~", "I'm a little angel ♥"]
    static let flyClick = ["Hehe, catch me!", "Can't catch me~", "Wheee!", "✨", "Boop!"]
    static let catchSelf = ["Hehe, I can fly!", "Nice try~", "Saved myself!", "Whoops — flying!"]
}

/// Things to do when bored: an animation from pet.json, a sparkle to go with it, and some lines.
struct Activity {
    let name: String
    let title: String
    let anim: String
    let particle: String?
    let rate: Double
    let lines: [String]
}

extension Activity {
    static let all: [Activity] = [
        Activity(name: "gaming", title: "Play Games 🎮", anim: "gaming", particle: "starSmall", rate: 0.8,
                 lines: ["Gaming time!", "Just one more level…", "GG!", "Boss fight!"]),
        Activity(name: "reading", title: "Read a Book 📖", anim: "reading", particle: nil, rate: 0,
                 lines: ["This book is so good…", "Shh, I'm reading~", "*turns page*", "Just one more chapter."]),
        Activity(name: "working", title: "Work on the Laptop 💻", anim: "working", particle: nil, rate: 0,
                 lines: ["Let's be productive!", "Working hard~", "*tap tap tap*", "We can do this together!"]),
        Activity(name: "studying", title: "Study ✏️", anim: "studying", particle: nil, rate: 0,
                 lines: ["Studying hard!", "Hmm, what's the answer…", "Taking notes~", "I'll ace the test!"]),
        Activity(name: "ramen", title: "Eat Ramen 🍜", anim: "ramen", particle: "heartSmall", rate: 0.6,
                 lines: ["Ramen time!", "Slurp~", "So yummy!", "Itadakimasu!"]),
        Activity(name: "drinking", title: "Bubble Tea 🧋", anim: "drinking", particle: "heartSmall", rate: 0.5,
                 lines: ["Bubble tea ♥", "*sip*", "Stay hydrated!", "Tapioca!"]),
        Activity(name: "snack", title: "Snack Break 🍿", anim: "snack", particle: "sparkleSmall", rate: 0.6,
                 lines: ["Snack break!", "Munch munch", "Want some?"]),
        Activity(name: "singing", title: "Sing a Song 🎤", anim: "singing", particle: "note", rate: 2.2,
                 lines: ["♪ La la la ♪", "♫ Do re mi ♫", "Sing with me!", "♪ ♫ ♪"]),
        Activity(name: "plushie", title: "Hug the Bunny 🐰", anim: "plushie", particle: "heartSmall", rate: 1.0,
                 lines: ["My bunny friend ♥", "Cuddles!", "Isn't it cute?"]),
        Activity(name: "heart", title: "Hold a Big Heart 💗", anim: "hug", particle: "heartLight", rate: 1.2,
                 lines: ["This is for you!", "♥♥♥", "Love you lots!"]),
    ]
}

extension Pet {
    var canFly: Bool { (flightOnly || Settings.shared.canFly) && lib.has("fly") }
    var isFlying: Bool { state == .fly }

    /// Activities this pet has drawings for.
    var activities: [Activity] { Activity.all.filter { lib.has($0.anim) } }

    // MARK: Flying

    /// Takes off from wherever she is (ground, mid-air or a drag release).
    func startFlying(_ mode: FlyMode = .roam, legs: Int? = nil, line: String? = nil) {
        guard canFly, state != .sleep, state != .ko else { return }
        let alreadyMoving = state == .air || state == .dragged || state == .fly
        chase = nil
        onGround = false
        platform = nil
        platformFrame = nil
        thrown = false
        dizzy = false
        spin = 0
        bounces = 0
        setState(.fly)
        flightDash = false
        flightAccent = nil
        flyMode = flightOnly && mode == .land ? .roam : mode
        flyLegs = legs ?? Int.random(in: 2...4)
        flyPause = 0
        flyClock = -1
        if !alreadyMoving && !flightOnly {
            vel = CGVector(dx: 0, dy: 240 * sizeFactor)      // a little hop into the air
            spawnDust()
        }
        pickFlyTarget()
        play("fly", restart: true)
        spawnBurst("sparkleSmall", count: 3)
        Sfx.play(.fly, volume: 0.38)
        if let line { if !line.isEmpty { say(line) } } else { say(Lines.takeOff, chance: 0.55) }
    }

    /// Ends the flight at the nearest sensible spot.
    func landSoon() {
        if flightOnly { idle(duration: 4); maintainFlight(); return }
        guard state == .fly else { return }
        flyMode = .land
        flyPause = 0
        pickFlyTarget()
    }

    /// Runs `action` once she is standing somewhere: right away, or after landing.
    func whenGrounded(_ action: @escaping () -> Void) {
        if flightOnly { maintainFlight(); action(); return }
        if onGround && state != .fly { action(); return }
        afterLanding = action
        if state == .fly { landSoon() }
    }

    func pickFlyTarget() {
        let h = displaySize
        switch flyMode {
        case .cursor:
            flyTarget = cursorPerch()
        case .roam:
            let frames = World.shared.visibleFrames
            let vf = (frames.count > 1 && chance(0.2)) ? frames.randomElement()! : World.shared.screenFrame(containing: pos)
            var p = pos
            for _ in 0..<8 {
                p = CGPoint(x: between(vf.minX + h * 0.6, vf.maxX - h * 0.6),
                            y: between(vf.minY + h * 0.4, vf.maxY - h * 1.3))
                let d = p.distance(to: pos)
                if d > 200 && d < 1000 { break }
            }
            flyTarget = p
        case .land:
            flyTarget = landingSpot()
        }
        if flightOnly { flyTarget = flightPosition(flyTarget) }
    }

    /// A point a little above somewhere she can stand: near food if there is any, sometimes a window top.
    private func landingSpot() -> CGPoint {
        let h = displaySize
        let clearance = h + 10
        let vf = World.shared.screenFrame(containing: pos)
        var x = clamp(pos.x + between(-320, 320), vf.minX + h * 0.5, vf.maxX - h * 0.5)
        if let food = manager?.toys.nearestFood(for: self), hunger < 92 {
            x = food.pos.x + (food.pos.x > pos.x ? -1 : 1) * h * 0.35
        } else if Settings.shared.walkOnWindows && chance(0.45) {
            let floor = CGPoint(x: pos.x, y: vf.minY)
            let tops = World.shared.platformsAbove(floor, maxRise: 5000, maxReach: 5000, clearance: clearance)
                .filter { vf.contains(CGPoint(x: $0.x, y: $0.y + 2)) }
            if let t = tops.randomElement() { return CGPoint(x: t.x, y: t.y + 28 * sizeFactor) }
        }
        let g = World.shared.ground(x: x, below: max(pos.y, vf.minY + 1), clearance: clearance,
                                    useWindows: Settings.shared.walkOnWindows)
        return CGPoint(x: x, y: (g?.y ?? vf.minY) + 28 * sizeFactor)
    }

    /// Beside the pointer, at about its height, on whichever side she is coming from.
    private func cursorPerch() -> CGPoint {
        let m = NSEvent.mouseLocation
        let h = displaySize
        let side: CGFloat = pos.x < m.x ? -1 : 1
        let vf = World.shared.screenFrame(containing: m)
        return CGPoint(x: clamp(m.x + side * h * 0.6, vf.minX + h * 0.4, vf.maxX - h * 0.4),
                       y: clamp(m.y - h * 0.5, vf.minY, vf.maxY - h * 1.1))
    }

    func updateFly(_ dt: Double) {
        let s = sizeFactor
        let h = displaySize
        if !canFly && flyMode != .land { landSoon() }
        if flyMode == .cursor { flyTarget = cursorPerch() }
        if flightOnly { flyTarget = flightPosition(flyTarget) }

        // Steer towards the target, easing in on arrival.
        let to = CGVector(dx: flyTarget.x - pos.x, dy: flyTarget.y - pos.y)
        let dist = hypot(to.dx, to.dy)
        let boost: CGFloat = flyMode == .cursor && dist > 500 ? 1.7 : 1
        let maxSpeed = (flightOnly && flightDash ? 380 : 250) * s * CGFloat(Settings.shared.speed) * boost
        var desired = CGVector.zero
        if flyPause > 0 {
            flyPause -= dt
        } else if dist > 0.5 {
            let sp = min(maxSpeed, dist * 2.4)
            desired = CGVector(dx: to.dx / dist * sp, dy: to.dy / dist * sp)
        }
        let k = CGFloat(min(1, dt * 3.2))
        vel.dx += (desired.dx - vel.dx) * k
        vel.dy += (desired.dy - vel.dy) * k
        let before = pos
        pos.x += vel.dx * CGFloat(dt)
        pos.y += vel.dy * CGFloat(dt)
        // Stay on the screens (their combined area, so she can cross from one display to another).
        let all = World.shared.visibleFrames.reduce(CGRect.null) { $0.union($1) }
        if !all.isNull {
            pos.x = clamp(pos.x, all.minX + halfWidth, all.maxX - halfWidth)
            pos.y = clamp(pos.y, all.minY, all.maxY - h * 1.05)
        }
        // Trail sparkles stay where they were dropped instead of travelling with her.
        let moved = CGVector(dx: pos.x - before.x, dy: pos.y - before.y)
        for i in particles.indices where particles[i].trail {
            particles[i].pos.x -= moved.dx
            particles[i].pos.y -= moved.dy
        }

        // Look where she's going; hover beside the pointer facing it.
        let speed = hypot(vel.dx, vel.dy)
        if abs(vel.dx) > 25 * s { facingRight = vel.dx > 0 }
        else if flyMode == .cursor { facingRight = NSEvent.mouseLocation.x > pos.x }
        // Separate speed thresholds avoid flickering between fly and hover while slowing
        // down. Keep the cycle's phase so changing speed never snaps back to frame zero.
        let flyThreshold: CGFloat = anim.name == "hover" ? 95 : 65
        if let accent = flightAccent, anim.name == accent, animTime >= anim.duration { flightAccent = nil }
        let flightAnim = flightAccent ?? (speed > flyThreshold * s || !lib.has("hover")
            ? (flightOnly && flightDash ? "run" : "fly") : "hover")
        if anim.name != flightAnim {
            let phase = (animTime / anim.duration).truncatingRemainder(dividingBy: 1)
            play(flightAnim)
            animTime = phase * anim.duration
        }

        // Gentle bob, and a tilt into climbs and dives.
        let t = CGFloat(stateTime)
        offset = CGPoint(x: 0, y: sin(t * 3.1) * 5 * s)
        let tilt = clamp(vel.dy / max(maxSpeed, 1) * 0.25, -0.25, 0.25)
        rotation += ((facingRight ? 1 : -1) * tilt - rotation) * CGFloat(min(1, dt * 5))
        pivot = CGPoint(x: 0, y: spriteHeight * 0.5)
        squash += (1 - squash) * CGFloat(min(1, dt * 6))

        flyAcc += dt * (speed > 60 * s ? 8 : 1.6)
        while flyAcc >= 1 { flyAcc -= 1; spawnTrail() }

        if flightOnly {
            maintainFlight()
            if energy < 12 { goToSleep(); return }
            if hunger < 80, let food = manager?.toys.nearestFood(for: self) {
                startChase(.toy(food), run: true); return
            }
            if flyMode == .roam && stateTime > 35 { decideAirborne(); return }
        }

        // Reasons to come down.
        if !flightOnly && flyMode != .land {
            if energy < 12 { say("I'm getting tired…"); landSoon() }
            else if flyMode == .roam && stateTime > 50 { landSoon() }
            else if flyMode == .roam, hunger < 80, manager?.toys.nearestFood(for: self) != nil, ready("flyFood", 3) {
                say(Lines.food, chance: 0.6)
                landSoon()
            }
        }

        if flyMode == .cursor && flyClock >= 0 {
            flyClock += dt
            let m = NSEvent.mouseLocation
            let stay = Settings.shared.followCursor && m.y - groundBelow() > h * 2.2
            if flyClock > (stay ? 1e9 : 6) { flyMode = .roam; flyLegs = 1; pickFlyTarget() }
        }

        let arriveR: CGFloat = (flyMode == .cursor ? 30 : 14) * s
        guard dist < arriveR, flyPause <= 0 else { return }
        switch flyMode {
        case .roam:
            flyLegs -= 1
            if flyLegs <= 0 {
                if flightOnly { idle(duration: rnd(1.5...3.5)); return }
                flyMode = .land
            } else {
                flyPause = rnd(0.6...2.4)
                if chance(0.35) { say(Lines.flying, chance: 0.6) }
                if chance(0.3) { spawnBurst("heartSmall", count: 2) }
            }
            pickFlyTarget()
        case .cursor:
            if flyClock < 0 {
                flyClock = 0
                say(Lines.comeHere, chance: 0.8)
                spawnBurst("heartSmall", count: 3)
            }
        case .land:
            touchDown()
        }
    }

    /// The last few points: drop onto whatever is below and let the normal landing take over.
    private func touchDown() {
        if flightOnly { idle(duration: 3); return }
        rotation = 0
        pivot = .zero
        offset = .zero
        vel = CGVector(dx: vel.dx * 0.3, dy: -90)
        setState(.air)
        play("jumpDown")
    }

    private func groundBelow() -> CGFloat {
        let vf = World.shared.screenFrame(containing: pos)
        return World.shared.ground(x: pos.x, below: pos.y, clearance: displaySize + 10,
                                   useWindows: Settings.shared.walkOnWindows)?.y ?? vf.minY
    }

    /// Height of her feet above whatever she would land on.
    var heightAboveGround: CGFloat { pos.y - groundBelow() }

    private func spawnTrail() {
        let s = sizeFactor
        let h = displaySize
        let back: CGFloat = facingRight ? -1 : 1
        let name = ["sparkleSmall", "starSmall", "sparkleSmall", "sparkle"].randomElement()!
        var p = Particle(effect: name, text: nil,
                         pos: CGPoint(x: back * h * CGFloat(rnd(0.15...0.45)), y: h * CGFloat(rnd(0.2...0.6)) + offset.y),
                         vel: CGVector(dx: CGFloat(rnd(-10...10)), dy: CGFloat(rnd(-25...5))),
                         life: 0.6, maxLife: 0.6, size: CGFloat(rnd(9...15)) * s)
        p.spin = CGFloat(rnd(-3...3))
        p.trail = true
        particles.append(p)
        if particles.count > 40 { particles.removeFirst(particles.count - 40) }
    }

    /// A click while she's flying.
    func flyClicked(count: Int) {
        if count >= 2 { say("Okay, coming down!", duration: 1.4); landSoon(); return }
        happiness = min(100, happiness + 1)
        spawnBurst("sparkle", count: 2)
        Sfx.play(.click, volume: 0.38)
        say(Lines.flyClick.randomElement()!, duration: 1.3)
        if flyMode == .roam { flyLegs += 1; flyPause = 0; pickFlyTarget() }   // dart off somewhere else
    }

    // MARK: Activities

    func startActivity(_ a: Activity? = nil, duration: Double? = nil) {
        guard let a = a ?? activities.randomElement() else { randomEmote(); return }
        var e = Emote(anim: a.anim, duration: duration ?? rnd(9...20), particle: a.particle, rate: a.rate,
                      motion: .breathe, lines: a.lines, sayChance: 0.8)
        if a.name == "singing" { e.motion = .sway }
        activityLines = a.lines
        setState(.emote, duration: e.duration)
        emote = e
        emoteAcc = 0.4
        play(a.anim, restart: true)
        if let l = a.lines.randomElement(), chance(e.sayChance) { say(l) }
    }

    private func between(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        a < b ? CGFloat.random(in: a...b) : (a + b) / 2
    }
}
