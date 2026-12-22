import AppKit

/// Permanent flight uses the ordinary needs, emotes and activities, but never
/// turns their logical rest states into ground contact or gravity-driven motion.
extension Pet {
    var flightOnly: Bool { lib.flightOnly }

    func flightPosition(_ target: CGPoint) -> CGPoint {
        let frame = World.shared.screenFrame(containing: target)
        let horizontal = min(max(halfWidth, spriteWidth * 0.48), frame.width * 0.45)
        let bottom = frame.minY + max(18, displaySize * 0.1)
        let top = max(bottom, frame.maxY - max(displaySize * 1.1, spriteHeight) - 8)
        return CGPoint(x: clamp(target.x, frame.minX + horizontal, frame.maxX - horizontal),
                       y: clamp(target.y, bottom, top))
    }

    func maintainFlight() {
        onGround = false
        platform = nil
        platformFrame = nil
        if state != .dragged { pos = flightPosition(pos) }
    }

    func decideAirborne() {
        after = nil
        chase = nil
        maintainFlight()
        if let next = afterLanding { afterLanding = nil; next(); return }
        if energy < 12 { goToSleep(); return }
        if let food = manager?.toys.nearestFood(for: self), hunger < 92 {
            startChase(.toy(food), run: hunger < 60); return
        }
        if let ball = manager?.toys.ball, energy > 15, chance(0.6) {
            startChase(.toy(ball), run: true); return
        }
        if Settings.shared.followCursor { startChase(.cursor, run: true); return }
        if happiness < 20 && ready("sad", 120) { doEmote("cry"); return }
        switch Int.random(in: 0..<12) {
        case 0...3: wander(run: chance(0.3))
        case 4: idle(look: true)
        case 5: sitDown()
        case 6: energy < 45 ? goToSleep() : lounge()
        case 7: chatter()
        case 8: dance()
        case 9: startActivity()
        default: randomEmote()
        }
    }

    func boostFlight(toward target: CGPoint? = nil) {
        guard state != .sleep && state != .ko else { return }
        startFlying(.roam, legs: 1, line: "")
        flyTarget = flightPosition(target ?? CGPoint(x: pos.x + (facingRight ? 100 : -100),
                                                      y: pos.y + displaySize * 0.7))
        flightDash = true
        flightAccent = flyTarget.y >= pos.y ? "jumpUp" : "jumpDown"
        play(flightAccent!, restart: true)
    }

    func updateAirborneChase(_ dt: Double) {
        guard let target = chase else { decideAirborne(); return }
        let frame = World.shared.screenFrame(containing: pos)
        var destination: CGPoint
        var radius = max(12, displaySize * 0.08)
        switch target {
        case .x(let x): destination = CGPoint(x: x, y: pos.y)
        case .cursor:
            let mouse = NSEvent.mouseLocation
            destination = CGPoint(x: mouse.x + (pos.x < mouse.x ? -1 : 1) * displaySize * 0.55,
                                  y: mouse.y - displaySize * 0.45)
        case .toy(let toy):
            guard !toy.removed, toy.claimedBy == nil || toy.claimedBy === self else { decideAirborne(); return }
            destination = toy.pos
            radius = max(radius, toy.size * 0.5 + 12)
        case .pet(let pet):
            destination = CGPoint(x: pet.pos.x + (pos.x < pet.pos.x ? -1 : 1) * displaySize * 0.5, y: pet.pos.y)
            radius = max(radius, displaySize * 0.2)
        case .wall(let side), .edge(let side):
            destination = CGPoint(x: side < 0 ? frame.minX : frame.maxX, y: pos.y)
        }
        destination = flightPosition(destination)
        let dx = destination.x - pos.x, dy = destination.y - pos.y, distance = hypot(dx, dy)
        if distance < radius {
            vel = .zero
            arrive(target)
            return
        }
        let speed = (chaseRun ? 280.0 : 125.0) * sizeFactor * CGFloat(Settings.shared.speed)
        let desired = min(speed, distance * 3)
        let easing = CGFloat(min(1, dt * 7))
        vel.dx += (dx / max(distance, 1) * desired - vel.dx) * easing
        vel.dy += (dy / max(distance, 1) * desired - vel.dy) * easing
        pos.x += vel.dx * CGFloat(dt)
        pos.y += vel.dy * CGFloat(dt)
        if abs(dx) > 8 { facingRight = dx > 0 }
        play(chaseRun ? "run" : "walk")
        if stateTime > stateDuration { idle(duration: 1) }
    }
}
