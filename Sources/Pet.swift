import AppKit

enum PetState: String {
    case idle, walk, run, chase, sit, lounge, sleep, air, landing, dragged, climb, emote, ko, peek, eat, fly
}

enum Motion { case none, bob, shake, bounce, sway, wobble, breathe, jitter }

struct Emote {
    var anim: String
    var duration: Double
    var particle: String? = nil
    var rate: Double = 0
    var motion: Motion = .none
    var sound: VoiceCue? = nil
    var lines: [String] = []
    var sayChance: Double = 0.6
}

struct Particle {
    var effect: String?
    var text: String?
    var pos: CGPoint          // points, relative to the foot
    var vel: CGVector
    var life: Double
    let maxLife: Double
    var size: CGFloat         // points (height)
    var angle: CGFloat = 0
    var spin: CGFloat = 0
    var gravity: CGFloat = 0
    var wiggle: CGFloat = 0
    var trail = false         // left behind in place (flight sparkles) rather than moving with her
}

struct Bubble {
    var text: String
    var life: Double
    let maxLife: Double
}

enum ChaseTarget {
    case x(CGFloat)
    case toy(Toy)
    case cursor
    case wall(Int)            // -1 left, +1 right
    case edge(Int)            // walk to a screen edge, then peek
    case pet(Pet)
}

enum Lines {
    static let chatter = ["What are you working on?", "Don't forget to drink water!", "La la la ♪", "Take a little break soon, okay?",
                          "*hums*", "I like it here.", "You're doing great!", "Stretch your back~", "Hehe ♪", "Is it snack time yet?",
                          "Pet me! Pet me!", "Today feels like a good day.", "Remember to blink!", "I'm keeping you company ♥"]
    static let hungry = ["I'm hungry…", "Snack, please?", "My tummy is rumbling…", "Is there any food?"]
    static let sleepy = ["*yaaawn*", "So sleepy…", "Nap time…"]
    static let thrown = ["Wheee!", "Whoaaa!", "Aaaah!", "Weeee~"]
    static let again = ["Again! Again!", "That was fun!", "Hehe, I landed it!"]
    static let ko = ["Ow ow ow…", "@_@", "Seeing stars…", "Ouchie…"]
    static let drag = ["Whoa!", "Eek!", "Where are we going?", "Up we go~", "Hey, put me down!"]
    static let eat = ["Yummy!", "Nom nom nom", "Delicious!", "Thank you!", "So good ♥"]
    static let food = ["Food!", "Ooh, a snack!", "Is that for me?", "Yay, food!"]
    static let ball = ["Ball!", "I'll get it!", "Hehe!"]
    static let wakeGrumpy = ["Five more minutes…", "Mmh… I'm up, I'm up.", "Was sleeping…"]
    static let peek = ["Peekaboo!", "I see you~", "Hehe, hiding!"]
    static let annoyed = ["Hmph!", "Stop poking me!", "Hey! That's rude!", "Grr…"]
    static let pat = ["Hehe~", "♥", "More pats please!", "That's nice…", "Purr~"]
    static let tickle = ["Hahaha! That tickles!", "Stop it, hehe!", "Ahaha!"]
    static let friend = ["Hi friend!", "Hello!", "Wanna play?", "Hiii!"]
    static let shaken = ["Stop shaking meee!", "Dizzyyy…", "Aaaah!"]
    static let comeHere = ["Here I am!", "Coming!", "You called?"]
    static let cantReach = ["I can't reach it…", "Hmm, too high…"]
    static let welcomeBack = ["Welcome back!", "You're back!", "Missed you!"]
    static let startled = ["!", "Eek!", "Whoa, fast!"]

    static func greeting() -> String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<12: return "Good morning!"
        case 12..<17: return "Good afternoon!"
        case 17..<22: return "Good evening!"
        default: return "It's late… don't stay up too long!"
        }
    }
}

let emotes: [String: Emote] = [
    "happy": Emote(anim: "happy", duration: 1.8, particle: "sparkle", rate: 2.5, motion: .bob, sound: .happy),
    "excited": Emote(anim: "excited", duration: 1.6, particle: "sparkleSmall", rate: 4, motion: .bounce, lines: Lines.again, sayChance: 0.5),
    "love": Emote(anim: "love", duration: 2.2, particle: "heart", rate: 3, motion: .bob, lines: Lines.pat, sayChance: 0.3),
    "bliss": Emote(anim: "bliss", duration: 2.0, particle: "heartSmall", rate: 3, motion: .sway, lines: Lines.pat, sayChance: 0.3),
    "hug": Emote(anim: "hug", duration: 2.6, particle: "heartLight", rate: 2, motion: .sway, lines: ["I love you!", "Big hug!", "♥♥♥"]),
    "giggle": Emote(anim: "giggle", duration: 1.6, particle: "sparkleSmall", rate: 2, motion: .jitter, sound: .giggle),
    "laugh": Emote(anim: "laugh", duration: 2.0, particle: "sparkleSmall", rate: 3, motion: .jitter, sound: .giggle, lines: Lines.tickle, sayChance: 0.8),
    "annoyed": Emote(anim: "smug", duration: 2.0, particle: "anger", rate: 1.4, motion: .shake, sound: .annoyed, lines: Lines.annoyed, sayChance: 0.9),
    "cry": Emote(anim: "cry", duration: 2.6, particle: "sweat", rate: 1.6, motion: .wobble, lines: ["Waaah…", "*sniff*", "Nobody plays with me…"]),
    "shocked": Emote(anim: "shocked", duration: 1.1, motion: .jitter, lines: Lines.startled, sayChance: 0.5),
    "surprised": Emote(anim: "surprised", duration: 1.2, motion: .bounce),
    "confused": Emote(anim: "confused", duration: 2.0, motion: .sway, lines: ["Hmm?", "Huh?", "What's that?"], sayChance: 0.5),
    "think": Emote(anim: "think", duration: 3.0, motion: .none, lines: ["Hmm…", "Let me think…", "I wonder…"], sayChance: 0.4),
    "thumbsUp": Emote(anim: "thumbsUp", duration: 1.8, particle: "sparkle", rate: 1.5, motion: .bob, lines: ["Nice!", "You got this!", "Good job!"]),
    "flex": Emote(anim: "flex", duration: 2.0, particle: "sparkle", rate: 2.5, motion: .bounce, lines: ["I'm strong!", "Let's do this!", "Power!"]),
    "wink": Emote(anim: "wink", duration: 1.4, particle: "heartSmall", rate: 1.2, motion: .bob),
    "chatty": Emote(anim: "chatty", duration: 2.8, motion: .bob),
    "content": Emote(anim: "content", duration: 2.2, motion: .breathe),
    "dance": Emote(anim: "dance", duration: 5.0, particle: "note", rate: 2.2, motion: .bounce, lines: ["♪ La la la ♪", "Dance with me!", "♪♫♪"], sayChance: 0.5),
    "click": Emote(anim: "click", duration: 0.9, particle: "sparkleSmall", rate: 5, motion: .none, sound: .click),
    "notice": Emote(anim: "notice", duration: 1.2, motion: .bounce),
    "yawn": Emote(anim: "yawn", duration: 1.8, motion: .breathe, lines: Lines.sleepy, sayChance: 0.7),
    "wave": Emote(anim: "wave", duration: 1.8, particle: "sparkleSmall", rate: 1.5, motion: .sway, sound: .greeting),
    "dizzy": Emote(anim: "dizzy", duration: 2.0, particle: "swirl", rate: 2, motion: .wobble, lines: Lines.ko, sayChance: 0.6),
    "wake": Emote(anim: "wake", duration: 1.2, motion: .none),
    "eatSnack": Emote(anim: "eat", duration: 2.6, particle: "heartSmall", rate: 1.2, motion: .bob, sound: .eat),
    "sitLook": Emote(anim: "sitLook", duration: 3.0, motion: .breathe),
    "evolving": Emote(anim: "excited", duration: 2.6, particle: "sparkle", rate: 14, motion: .jitter, sound: .happy,
                      lines: ["Huh? I feel… sparkly!", "Something's happening!"], sayChance: 1),
    "devolving": Emote(anim: "dizzy", duration: 2.6, particle: "swirl", rate: 5, motion: .jitter,
                       lines: ["Oh no… I feel so weak…", "I can't… stay big…"], sayChance: 1),
]

final class Pet {
    let id: UUID
    private(set) var species: String
    var name: String
    var lib: SpriteLibrary
    weak var manager: PetManager?
    var window: PetWindow!
    var view: PetView!

    // Physics (points, AppKit global coordinates; `pos` is the point between the feet)
    var pos: CGPoint
    var vel = CGVector.zero
    var facingRight = true
    var onGround = false
    var platform: CGWindowID?
    var platformFrame: CGRect?
    var bounces = 0
    var thrown = false
    var spin: CGFloat = 0

    // Rendering
    var anim: Animation
    var animTime = 0.0
    var rotation: CGFloat = 0
    var pivot = CGPoint.zero
    var squash: CGFloat = 1
    var offset = CGPoint.zero
    var forceFlip: Bool?
    var particles: [Particle] = []
    var bubble: Bubble?

    // Behaviour
    var state: PetState = .air
    var stateTime = 0.0
    var stateDuration = 2.0
    var emote: Emote?
    var emoteAcc = 0.0
    var after: (() -> Void)?
    var chase: ChaseTarget?
    var chaseRun = false
    var walkDir: CGFloat = 1
    var climbSide = 0
    var koPhase = 0
    var zzAcc = 0.0

    // Flying and activities (see Flight.swift)
    var flyMode = FlyMode.roam
    var flyTarget = CGPoint.zero
    var flyLegs = 0
    var flyPause = 0.0
    var flyClock = -1.0
    var flyAcc = 0.0
    var afterLanding: (() -> Void)?
    var activityLines: [String] = []
    var flyingWhenGrabbed = false
    var flightDash = false
    var flightAccent: String?

    // Needs, 0...100
    var hunger = 80.0
    var energy = 85.0
    var happiness = 70.0
    /// Set once all three reach the evolution threshold. It sticks, so needs drifting back
    /// down while she finishes a flight or a nap can't cancel it.
    private var readyToEvolve = false

    // Interaction tracking
    var clickTimes: [TimeInterval] = []
    var strokeTimes: [TimeInterval] = []
    var strokeDir: CGFloat = 0
    var strokeTravel: CGFloat = 0
    var hoverTime = 0.0
    var lastMouse = NSEvent.mouseLocation
    var mouseSpeed: CGFloat = 0
    var pressing = false
    var dragging = false
    var pressStart = CGPoint.zero
    var grabOffset = CGPoint.zero
    var dragSamples: [(TimeInterval, CGPoint)] = []
    var shakeTimes: [TimeInterval] = []
    var shakeDir: CGFloat = 0
    var dizzy = false
    var cooldowns: [String: TimeInterval] = [:]
    var scrollAccum: CGFloat = 0

    init(id: UUID = UUID(), name: String, species: String = "mochi", lib: SpriteLibrary, at p: CGPoint) {
        self.id = id
        self.species = species
        self.name = name
        self.lib = lib
        self.pos = p
        self.anim = lib.anim("fall")
        window = PetWindow(pet: self)
        view = window.petView
        layoutChanged()
    }

    // MARK: Geometry

    /// Standing height in points, including this species’ multiplier.
    var displaySize: CGFloat { CGFloat(Settings.shared.size) * lib.sizeFactor }

    /// Points per sheet pixel for a frame of scale 1.
    var pointScale: CGFloat { displaySize / lib.baseHeight }
    var sizeFactor: CGFloat { displaySize / 110 }
    var currentFrame: Frame { anim.frame(at: animTime) }
    var spriteHeight: CGFloat { (CGFloat(currentFrame.height) - currentFrame.anchorY) * currentFrame.scale * pointScale }
    var spriteWidth: CGFloat { CGFloat(currentFrame.width) * currentFrame.scale * pointScale }
    var halfWidth: CGFloat { displaySize * lib.bodyHalfWidth }
    var headPoint: CGPoint { CGPoint(x: pos.x, y: pos.y + displaySize * 0.75) }

    var flipped: Bool {
        if let forceFlip { return forceFlip }
        switch anim.faces {
        case .left: return facingRight
        case .right: return !facingRight
        case .front: return false
        }
    }

    /// Canvas: the window is larger than the sprite so rotation, particles and the speech bubble fit.
    var canvasSize = CGSize(width: 300, height: 300)
    var footLocal = CGPoint(x: 150, y: 60)

    func layoutChanged() {
        let s = lib.maxExtent * pointScale
        let w = max(2 * s + 40, 300)
        footLocal = CGPoint(x: (w / 2).rounded(), y: (s * 0.55 + 12).rounded())
        canvasSize = CGSize(width: w.rounded(), height: (footLocal.y + s * 1.15 + 110).rounded())
        window.setContentSize(canvasSize)
        view.frame = CGRect(origin: .zero, size: canvasSize)
        syncWindow()
    }

    func syncWindow() {
        let o = CGPoint(x: (pos.x - footLocal.x).rounded(), y: (pos.y - footLocal.y).rounded())
        if window.frame.origin != o { window.setFrameOrigin(o) }
    }

    /// Sprite transform in view coordinates, the frame's drawing rect, and the frame.
    func spriteGeometry() -> (CGAffineTransform, CGRect, Frame) {
        let f = currentFrame
        let k = pointScale * f.scale
        let w = CGFloat(f.width) * k, h = CGFloat(f.height) * k
        let motion = anim.motion.sample(at: animTime, duration: anim.duration)
        var t = CGAffineTransform(translationX: footLocal.x + offset.x,
                                  y: footLocal.y + offset.y + motion.lift * sizeFactor)
        if rotation != 0 {
            t = t.translatedBy(x: pivot.x, y: pivot.y).rotated(by: rotation).translatedBy(x: -pivot.x, y: -pivot.y)
        }
        let sy = squash * motion.stretch, sx = 1 / sy.squareRoot()
        t = t.scaledBy(x: (flipped ? -1 : 1) * sx, y: sy)
        return (t, CGRect(x: -f.anchorX * k, y: -f.anchorY * k, width: w, height: h), f)
    }

    /// Where a global point lands on the sprite: pixel coordinates in the frame (top-left origin).
    func spritePixel(at global: CGPoint) -> (x: Int, y: Int, frame: Frame)? {
        let local = CGPoint(x: global.x - window.frame.minX, y: global.y - window.frame.minY)
        let (t, rect, f) = spriteGeometry()
        let p = local.applying(t.inverted())
        guard rect.contains(p) else { return nil }
        let px = Int((p.x - rect.minX) / rect.width * CGFloat(f.width))
        let py = Int((rect.maxY - p.y) / rect.height * CGFloat(f.height))
        return (px, py, f)
    }

    func hitTest(global: CGPoint) -> Bool {
        guard window.isVisible else { return false }
        if bubbleRect().contains(CGPoint(x: global.x - window.frame.minX, y: global.y - window.frame.minY)) { return true }
        guard let h = spritePixel(at: global) else { return false }
        // Generous: accept if any nearby pixel is solid, so thin hair strands are still grabbable.
        for dy in stride(from: -3, through: 3, by: 3) {
            for dx in stride(from: -3, through: 3, by: 3) where h.frame.alpha(px: h.x + dx, h.y + dy) > 60 { return true }
        }
        return false
    }

    // MARK: State helpers

    func play(_ name: String, restart: Bool = false) {
        let a = lib.anim(name)
        if restart || a !== anim { anim = a; animTime = 0 }
    }

    func setState(_ s: PetState, duration: Double = .infinity, then: (() -> Void)? = nil) {
        state = s
        stateTime = 0
        stateDuration = duration
        after = then
        offset = .zero
        if s != .climb && s != .air && s != .dragged && s != .fly { rotation = 0; pivot = .zero }
        if s != .peek { forceFlip = nil }
        if s != .emote { emote = nil }
        activityLines = []
        if flightOnly {
            maintainFlight()
            if s != .fly && s != .chase && s != .dragged { vel = .zero }
        }
    }

    func ready(_ key: String, _ gap: TimeInterval) -> Bool {
        let t = now
        if let last = cooldowns[key], t - last < gap { return false }
        cooldowns[key] = t
        return true
    }

    func say(_ text: String, duration: Double? = nil) {
        guard Settings.shared.bubbles else { return }
        let d = duration ?? (2.2 + Double(text.count) * 0.05)
        bubble = Bubble(text: text, life: d, maxLife: d)
    }

    func say(_ pool: [String], chance p: Double = 1) {
        if let s = pool.randomElement(), chance(p) { say(s) }
    }

    var isCalm: Bool { [.idle, .walk, .run, .sit, .lounge, .emote, .chase].contains(state) }

    // MARK: Actions

    func idle(look: Bool = false, duration: Double? = nil) {
        setState(.idle, duration: duration ?? rnd(2...5))
        play(look ? "look" : "idle")
    }

    func wander(run: Bool = false) {
        if flightOnly {
            guard state != .sleep && state != .ko else { return }
            startFlying(.roam, legs: Int.random(in: 1...3), line: "")
            flightDash = run
            play(run ? "run" : "walk")
            return
        }
        let vf = World.shared.screenFrame(containing: pos)
        // Lean towards the middle when near an edge.
        let towardCentre: CGFloat = pos.x < vf.midX ? 1 : -1
        walkDir = chance(0.65) ? towardCentre : -towardCentre
        if pos.x - vf.minX < 150 { walkDir = 1 }
        if vf.maxX - pos.x < 150 { walkDir = -1 }
        facingRight = walkDir > 0
        setState(run ? .run : .walk, duration: run ? rnd(1.2...3) : rnd(2.5...7))
        play(run ? "run" : "walk")
    }

    func doEmote(_ key: String, duration: Double? = nil, line: String? = nil, then: (() -> Void)? = nil) {
        guard var e = emotes[key] else { return }
        if let duration { e.duration = duration }
        setState(.emote, duration: e.duration, then: then)
        emote = e
        emoteAcc = 0.6
        play(e.anim, restart: true)
        if let s = e.sound { Sfx.play(s) }
        if let line { if !line.isEmpty { say(line) } } else if !e.lines.isEmpty { say(e.lines, chance: e.sayChance) }
    }

    func jump(toward target: CGPoint? = nil, height: CGFloat? = nil) {
        if flightOnly { boostFlight(toward: target); return }
        guard onGround || state == .climb else { return }
        let g = Physics.gravity
        var h = height ?? displaySize * rnd(0.6...1.0)
        var vx = (facingRight ? 1 : -1) * CGFloat(rnd(40...140)) * sizeFactor
        if let target {
            h = max(40, target.y - pos.y + 30)
            let vy = (2 * g * h).squareRoot()
            let tUp = vy / g
            let tDown = (2 * 30 / g).squareRoot()
            vx = (target.x - pos.x) / (tUp + tDown)
            facingRight = vx >= 0
        }
        vel = CGVector(dx: vx, dy: (2 * g * h).squareRoot())
        takeOff()
        play("jumpUp", restart: true)
        squash = 1.15
        Sfx.play(.jump, volume: 0.38)
    }

    private func takeOff() {
        onGround = false
        platform = nil
        platformFrame = nil
        thrown = false
        bounces = 0
        setState(.air)
    }

    func fall() {
        if flightOnly { startFlying(.roam, legs: 1, line: ""); return }
        guard state != .air else { return }
        onGround = false
        platform = nil
        platformFrame = nil
        setState(.air)
        play("fall")
    }

    func sitDown() {
        setState(.sit, duration: rnd(4...10)) { [weak self] in
            guard let self else { return }
            if self.energy < 40 && chance(0.5) { self.goToSleep() }
            else if chance(0.3) { self.lounge() }
            else { self.decide() }
        }
        play("sit")
    }

    func lounge() {
        setState(.lounge, duration: rnd(5...12)) { [weak self] in
            guard let self else { return }
            if self.energy < 45 && chance(0.6) { self.goToSleep() } else { self.doEmote("wake", then: { self.decide() }) }
        }
        play("lounge")
    }

    func goToSleep() {
        guard flightOnly || (onGround && state != .fly) else { whenGrounded { [weak self] in self?.goToSleep() }; return }
        doEmote("yawn") { [weak self] in
            guard let self else { return }
            self.setState(.sleep)
            self.play("sleep")
            self.zzAcc = 0
        }
    }

    func wakeUp(grumpy: Bool = false, line: String? = nil) {
        guard state == .sleep || state == .lounge else { return }
        doEmote("wake", line: line ?? (grumpy ? Lines.wakeGrumpy.randomElement() : nil)) { [weak self] in
            guard let self else { return }
            if grumpy { self.doEmote("annoyed", duration: 1.4, line: "") } else { self.decide() }
        }
    }

    func dance() { doEmote("dance", duration: rnd(4...7)) }

    func chatter() {
        doEmote("chatty", line: chance(0.15) ? Lines.greeting() : Lines.chatter.randomElement())
    }

    func randomEmote() {
        let pool = ["happy", "content", "thumbsUp", "flex", "wink", "think", "confused", "bliss", "giggle", "hug", "wave", "sitLook"]
        doEmote(pool.randomElement()!)
    }

    func knockOut(line: String? = nil) {
        setState(.ko)
        koPhase = 0
        play("hit", restart: true)
        Sfx.play(.hurt)
        happiness = max(0, happiness - 4)
        if let line { say(line) }
    }

    func startChase(_ target: ChaseTarget, run: Bool) {
        chase = target
        chaseRun = run
        setState(.chase, duration: 18)
        play(run ? "run" : "walk")
    }

    func comeHere() {
        if state == .sleep { wakeUp() ; return }
        if flightOnly { startChase(.cursor, run: true); return }
        if state == .fly { flyMode = .cursor; flyClock = -1; flyPause = 0; return }
        if !onGround { return }
        let m = NSEvent.mouseLocation
        let h = displaySize
        if canFly && (m.y - pos.y > h * 2.4 || abs(m.x - pos.x) > 750) {
            startFlying(.cursor, line: Lines.comeHere.randomElement())
            return
        }
        startChase(.cursor, run: true)
        say(Lines.comeHere, chance: 0.6)
    }

    func climbNearestWall() {
        let vf = World.shared.screenFrame(containing: pos)
        startChase(.wall(pos.x - vf.minX < vf.maxX - pos.x ? -1 : 1), run: chance(0.4))
    }

    func peekNearestEdge() {
        let vf = World.shared.screenFrame(containing: pos)
        startChase(.edge(pos.x - vf.minX < vf.maxX - pos.x ? -1 : 1), run: false)
    }

    func startClimb(side: Int) {
        if flightOnly { boostFlight(toward: CGPoint(x: pos.x, y: pos.y + displaySize)); return }
        let vf = World.shared.screenFrame(containing: pos)
        climbSide = side
        pos.x = side < 0 ? vf.minX : vf.maxX
        pos.y += spriteWidth * 0.5
        facingRight = side > 0
        setState(.climb, duration: rnd(2.5...6.5))
        rotation = side > 0 ? .pi / 2 : -.pi / 2
        pivot = .zero
        play("climb")
        onGround = false
        platform = nil
    }

    func startPeek(side: Int) {
        if flightOnly {
            setState(.peek, duration: 3)
            facingRight = side < 0
            play("peek")
            return
        }
        let vf = World.shared.screenFrame(containing: pos)
        setState(.peek, duration: rnd(3...5)) { [weak self] in
            guard let self else { return }
            self.pos.x = side < 0 ? vf.minX + self.halfWidth + 4 : vf.maxX - self.halfWidth - 4
            self.wander()
        }
        play("peek")
        // The drawing has the door on its left: mirror it at the right edge.
        forceFlip = side > 0
        let f = currentFrame
        let k = pointScale * f.scale
        pos.x = side < 0 ? vf.minX + f.anchorX * k : vf.maxX - f.anchorX * k
        say(Lines.peek, chance: 0.8)
    }

    func eat(_ toy: Toy) {
        toy.claimedBy = self
        setState(.eat, duration: 2.6) { [weak self] in
            guard let self else { return }
            self.manager?.toys.remove(toy)
            self.hunger = min(100, self.hunger + 35)
            self.happiness = min(100, self.happiness + 8)
            self.energy = min(100, self.energy + 5)
            self.doEmote(chance(0.5) ? "happy" : "love")
        }
        play("eat", restart: true)
        emote = emotes["eatSnack"]
        say(Lines.eat)
        Sfx.play(.eat)
    }

    func kick(_ ball: Toy) {
        let dir: CGFloat = ball.pos.x >= pos.x ? 1 : -1
        ball.vel = CGVector(dx: dir * CGFloat(rnd(380...760)), dy: CGFloat(rnd(380...700)))
        ball.onGround = false
        ball.lastTouched = now
        energy = max(0, energy - 1.5)
        happiness = min(100, happiness + 3)
        Sfx.play(.play, volume: 0.38)
        if chance(0.25) { say(["Hehe!", "Kick!", "Catch!"].randomElement()!) }
        if energy > 15 && chance(0.85) {
            doEmote(chance(0.5) ? "excited" : "happy", duration: 0.7, line: "") { [weak self] in
                guard let self else { return }
                if let b = self.manager?.toys.ball { self.startChase(.toy(b), run: true) } else { self.decide() }
            }
        } else {
            doEmote("happy", line: "That was fun!")
        }
    }

    func greet(_ other: Pet) {
        facingRight = other.pos.x > pos.x
        doEmote(chance(0.5) ? "wave" : "happy", line: Lines.friend.randomElement())
        spawnBurst("heartSmall", count: 3)
    }

    // MARK: Evolution

    /// How close she is to the next stage, 0...100; nil when there isn't one.
    var evolutionProgress: Double? {
        guard let e = lib.evolution else { return nil }
        return [hunger, energy, happiness].reduce(0) { $0 + min(1, $1 / e.at) } / 3 * 100
    }

    var canEvolve: Bool {
        guard readyToEvolve, let e = lib.evolution else { return false }
        return manager?.library(for: e.into) != nil
    }

    /// Becomes the next stage on the spot.
    private func evolve() {
        guard canEvolve, let into = lib.evolution?.into, let grown = manager?.library(for: into) else { decide(); return }
        become(into, grown)
        doEmote("excited", duration: 3, line: "Ta-da! I evolved into \(grown.name)!")
        squash = 0.7
        spawnBurst("sparkle", count: 10)
        spawnBurst("starSmall", count: 6)
        manager?.save()
    }

    /// True while any need is at or below the level that sends it back to the first stage.
    /// Food it can still eat comes first, so feeding it is a rescue right up to the last moment.
    var isDevolving: Bool {
        guard let d = lib.devolution, min(hunger, energy, happiness) <= d.at, manager?.library(for: d.into) != nil else { return false }
        return hunger >= 92 || manager?.toys.nearestFood(for: self) == nil
    }

    /// Back to the first stage, with that stage's low starting needs, to grow up all over again.
    private func devolve() {
        guard isDevolving, let into = lib.devolution?.into, let first = manager?.library(for: into) else { decide(); return }
        become(into, first)
        doEmote("confused", duration: 3, line: "I'm \(first.name) again… Let's start over!")
        squash = 0.7
        spawnBurst("starSmall", count: 6)
        manager?.save()
    }

    /// Same pet and colour, new drawings, and the needs that stage starts with, if it has any.
    /// A name you chose is kept; the default one follows the species.
    private func become(_ id: String, _ next: SpriteLibrary) {
        if name == lib.name { name = next.name }
        species = id
        readyToEvolve = false
        if let n = next.startingNeeds { (hunger, energy, happiness) = (n.hunger, n.energy, n.happiness) }
        lib = next.tinted(hue: lib.hue)
        layoutChanged()
        if flightOnly { maintainFlight() }
    }

    // MARK: Decision making

    func decide() {
        if flightOnly { decideAirborne(); return }
        if state == .fly { return }
        after = nil
        chase = nil
        guard onGround else { fall(); return }
        if let next = afterLanding { afterLanding = nil; next(); return }
        if canEvolve { doEmote("evolving") { [weak self] in self?.evolve() }; return }
        if isDevolving { doEmote("devolving") { [weak self] in self?.devolve() }; return }
        let s = Settings.shared
        // Naps early enough that playing alone never tires it all the way down to devolving.
        if energy < max(12, (lib.devolution?.at ?? 0) + 8) { goToSleep(); return }
        if let food = manager?.toys.nearestFood(for: self), hunger < 92 {
            if ready("foodSpotted", 8) { say(Lines.food, chance: 0.7) }
            startChase(.toy(food), run: hunger < 60)
            return
        }
        if let ball = manager?.toys.ball, energy > 15, chance(0.75) {
            if ready("ballSpotted", 10) { say(Lines.ball, chance: 0.5) }
            startChase(.toy(ball), run: true)
            return
        }
        if let d = lib.devolution, min(hunger, happiness) < d.at + 10, ready("fading", 90) {
            doEmote("cry", line: hunger < happiness ? "So hungry… I'm losing my power!" : "So lonely… I'm losing my power!")
            return
        }
        if s.followCursor {
            let m = NSEvent.mouseLocation
            if canFly && (m.y - pos.y > displaySize * 2.4 || abs(m.x - pos.x) > 900) { startFlying(.cursor, line: ""); return }
            if abs(m.x - pos.x) > 70 { startChase(.cursor, run: abs(m.x - pos.x) > 250) } else { idle(duration: 0.6) }
            return
        }
        if hunger < 25, ready("hungry", 90) {
            doEmote(hunger < 10 ? "cry" : "think", line: Lines.hungry.randomElement())
            return
        }
        if happiness < 20, ready("sad", 120) { doEmote("cry"); return }

        let hour = Calendar.current.component(.hour, from: Date())
        let night = hour >= 23 || hour < 6
        var options: [(Double, () -> Void)] = [
            (30, { self.wander() }),
            (10, { self.idle(look: true) }),
            (10, { self.idle() }),
            (9, { self.sitDown() }),
            (energy > 40 ? 7 : 1, { self.wander(run: true) }),
            (4, { self.jump() }),
            (9, { self.randomEmote() }),
            (7, { self.chatter() }),
            (happiness > 60 ? 4 : 1, { self.dance() }),
            (3, { self.lounge() }),
            ((energy < 45 ? 8 : 0) + (night ? 10 : 0), { self.goToSleep() }),
            (energy < 55 ? 4 : 0, { self.doEmote("yawn") }),
            (activities.isEmpty ? 0 : 8, { self.startActivity() }),
            (canFly && energy > 25 ? (night ? 1 : 6) : 0, { self.startFlying(.roam) }),
            (canFly && energy > 25 ? 2.5 : 0, { self.startFlying(.land, line: "") }),
        ]
        let vf = World.shared.screenFrame(containing: pos)
        let nearWall = min(pos.x - vf.minX, vf.maxX - pos.x) < 260
        if s.climbWalls && nearWall && platform == nil { options.append((5, { self.climbNearestWall() })) }
        if nearWall && platform == nil { options.append((2.5, { self.peekNearestEdge() })) }
        if s.walkOnWindows {
            let reach = displaySize * 3
            let targets = World.shared.platformsAbove(pos, maxRise: reach, maxReach: reach * 1.2, clearance: displaySize + 10)
            if let t = targets.randomElement() {
                options.append((9, { self.facingRight = t.x > self.pos.x; self.jump(toward: CGPoint(x: t.x, y: t.y)) }))
            }
        }
        let total = options.reduce(0) { $0 + $1.0 }
        var r = Double.random(in: 0..<max(total, 0.001))
        for (w, act) in options {
            r -= w
            if r < 0 { act(); return }
        }
        idle()
    }

    // MARK: Update

    func update(dt: Double) {
        stateTime += dt
        animTime += dt
        updateNeeds(dt)
        trackMouse(dt)

        switch state {
        case .idle: updateIdle(dt)
        case .walk, .run:
            if flightOnly { wander(run: state == .run) } else { updateWalk(dt) }
        case .chase:
            if flightOnly { updateAirborneChase(dt) } else { updateChase(dt) }
        case .air:
            if flightOnly { startFlying(.roam, legs: 1, line: "") } else { updateAir(dt) }
        case .landing:
            squash += (1 - squash) * CGFloat(min(1, dt * 12))
            if stateTime >= stateDuration { finishState() }
        case .dragged: updateDrag(dt)
        case .climb:
            if flightOnly { boostFlight() } else { updateClimb(dt) }
        case .emote: updateEmote(dt)
        case .ko: updateKO(dt)
        case .sleep: updateSleep(dt)
        case .fly: updateFly(dt)
        case .sit, .lounge, .peek, .eat:
            if state == .eat { updateEmote(dt) }
            stickToGround()
            if stateTime >= stateDuration { finishState() }
        }
        if state != .landing && state != .air { squash += (1 - squash) * CGFloat(min(1, dt * 10)) }
        if flightOnly { maintainFlight() }
        updateParticles(dt)
        if var b = bubble {
            b.life -= dt
            bubble = b.life > 0 ? b : nil
        }
    }

    private func finishState() {
        if let a = after { after = nil; a() } else { decide() }
    }

    private func updateNeeds(_ dt: Double) {
        if let e = lib.evolution, min(hunger, energy, happiness) >= e.at { readyToEvolve = true }
        let sleeping = state == .sleep
        hunger = max(0, hunger - dt * (sleeping ? 0.005 : 0.011))          // ~2.5 h from full to empty
        if sleeping {
            energy = min(100, energy + dt * 0.14)                           // ~12 min nap to recharge
        } else {
            let busy = [.run, .chase, .climb, .dragged, .fly].contains(state)
            energy = max(0, energy - dt * (busy ? 0.03 : 0.007))
        }
        happiness = max(0, happiness - dt * (hunger < 20 ? 0.012 : 0.0055))
    }

    private func trackMouse(_ dt: Double) {
        let m = NSEvent.mouseLocation
        let moved = m.distance(to: lastMouse)
        mouseSpeed = mouseSpeed * 0.6 + CGFloat(Double(moved) / max(dt, 0.001)) * 0.4
        let over = !dragging && hitTest(global: m)
        hoverTime = over ? hoverTime + dt : 0

        // Stroking: moving the cursor back and forth over her counts as petting.
        if over {
            let dx = m.x - lastMouse.x
            if abs(dx) > 0.3 {
                let dir: CGFloat = dx > 0 ? 1 : -1
                if dir != strokeDir {
                    if strokeTravel > 10 { strokeTimes.append(now) }
                    strokeTravel = 0
                    strokeDir = dir
                }
                strokeTravel += abs(dx)
            }
        }
        strokeTimes.removeAll { now - $0 > 1.6 }
        if strokeTimes.count >= 3 && ready("stroke", 1.1) { petted() }

        if Settings.shared.reactToCursor && !over && !pressing {
            let d = m.distance(to: headPoint)
            // Startle when the cursor whizzes past.
            if mouseSpeed > 4000 && d < 150 && [.idle, .walk, .sit].contains(state) && ready("startle", 12) {
                doEmote("shocked")
            }
            // Stop and look when hovered while walking.
        }
        if hoverTime > 0.6 && state == .walk && ready("hoverStop", 10) {
            facingRight = m.x > pos.x
            idle(duration: 2.5)
            if chance(0.4) { say(["Hm? Hi there!", "Yes?", "Hehe, hi!"].randomElement()!) }
        }
        lastMouse = m
    }

    private func updateIdle(_ dt: Double) {
        stickToGround()
        guard state == .idle else { return }
        // Turn to look at a nearby cursor.
        if Settings.shared.reactToCursor && lib.has("lookSide") {
            let m = NSEvent.mouseLocation
            let d = m.distance(to: headPoint)
            if d < 320 && hoverTime == 0 && abs(m.x - pos.x) > 25 {
                facingRight = m.x > pos.x
                play("lookSide")
            } else if anim.name == "lookSide" {
                play("idle")
            }
        }
        if stateTime >= stateDuration { finishState() }
    }

    private func walkSpeed(running: Bool) -> CGFloat {
        let base: CGFloat = running ? 150 : 46
        let mood: CGFloat = happiness < 25 ? 0.75 : 1
        return base * sizeFactor * CGFloat(Settings.shared.speed) * mood
    }

    private func updateWalk(_ dt: Double) {
        let speed = walkSpeed(running: state == .run)
        if !step(dir: walkDir, speed: speed, dt: dt, allowEdge: platform == nil || chance(0.02)) {
            // Blocked by a wall or a ledge.
            if blockedByWall(dir: walkDir) && Settings.shared.climbWalls && platform == nil && chance(0.35) {
                startClimb(side: walkDir > 0 ? 1 : -1)
                return
            }
            walkDir = -walkDir
            facingRight = walkDir > 0
        }
        if stateTime >= stateDuration { finishState() }
    }

    private func blockedByWall(dir: CGFloat) -> Bool {
        !World.shared.isOpen(CGPoint(x: pos.x + dir * (halfWidth + 2), y: pos.y + 12))
    }

    /// Moves along the ground. Returns false when blocked (wall, or a ledge when `allowEdge` is false).
    @discardableResult
    private func step(dir: CGFloat, speed: CGFloat, dt: Double, allowEdge: Bool) -> Bool {
        facingRight = dir > 0
        let nx = pos.x + dir * speed * CGFloat(dt)
        if blockedByWall(dir: dir) { return false }
        let clearance = displaySize + 10
        let g = World.shared.ground(x: nx + dir * halfWidth * 0.3, below: pos.y + 1, clearance: clearance,
                                    useWindows: Settings.shared.walkOnWindows)
        if (g == nil || g!.y < pos.y - 3) && !allowEdge { return false }
        pos.x = nx
        stickToGround()
        return true
    }

    /// Keeps her standing on whatever is below; starts a fall if the ground vanished.
    private func stickToGround() {
        guard onGround else { return }
        if let id = platform {
            if let f = World.shared.frame(of: id), !World.shared.isOccluded(CGPoint(x: pos.x, y: f.maxY + 3), behind: id) {
                if let old = platformFrame {
                    pos.x += f.minX - old.minX
                    pos.y += f.maxY - old.maxY
                }
                platformFrame = f
                if pos.x < f.minX + 4 || pos.x > f.maxX - 4 { fall() }
            } else {
                fall()
            }
            return
        }
        let clearance = displaySize + 10
        if let g = World.shared.ground(x: pos.x, below: pos.y + 1, clearance: clearance, useWindows: Settings.shared.walkOnWindows) {
            if g.y < pos.y - 1 { fall() }
            else if g.y > pos.y { pos.y = g.y }
        } else {
            fall()
        }
    }

    private func updateChase(_ dt: Double) {
        guard let target = chase else { decide(); return }
        let vf = World.shared.screenFrame(containing: pos)
        var tp: CGPoint
        var radius: CGFloat = 8
        switch target {
        case .x(let x): tp = CGPoint(x: x, y: pos.y)
        case .toy(let t):
            if t.removed || (t.claimedBy != nil && t.claimedBy !== self) { decide(); return }
            tp = t.pos
            radius = t.size * 0.5 + 12
        case .cursor:
            tp = NSEvent.mouseLocation
            radius = 30
        case .wall(let side), .edge(let side):
            tp = CGPoint(x: side < 0 ? vf.minX + halfWidth + 2 : vf.maxX - halfWidth - 2, y: pos.y)
            radius = 6
        case .pet(let p):
            tp = p.pos
            radius = 45 * sizeFactor
        }
        let dx = tp.x - pos.x
        let above = tp.y - pos.y
        if abs(dx) <= radius && (abs(above) < 50 || { if case .cursor = target { return true }; return false }()) {
            arrive(target)
            return
        }
        // The pointer is out of reach: fly up to it.
        if case .cursor = target, canFly, onGround, above > displaySize * 2.4, ready("flyChase", 3) {
            startFlying(.cursor, line: "Wait for me!")
            return
        }
        // Target above us: jump for it if reachable.
        if above > 40 && abs(dx) < 200 && onGround {
            if above < displaySize * 3.2 && ready("chaseJump", 1.0) {
                jump(toward: tp)
                return
            }
        }
        let dir: CGFloat = dx > 0 ? 1 : -1
        let speed = walkSpeed(running: chaseRun) * (chaseRun ? 1 : 1.2)
        play(chaseRun ? "run" : "walk")
        let allowEdge = above < -20 || abs(dx) > 40
        if !step(dir: dir, speed: speed, dt: dt, allowEdge: allowEdge) {
            switch target {
            case .wall(let side) where Settings.shared.climbWalls: startClimb(side: side); return
            case .wall(let side), .edge(let side): startPeek(side: side); return
            default:
                if case .cursor = target { idle(duration: 1); return }
                doEmote("confused", line: Lines.cantReach.randomElement()); return
            }
        }
        if stateTime > stateDuration {
            doEmote("confused", line: Lines.cantReach.randomElement())
        }
    }

    func arrive(_ target: ChaseTarget) {
        chase = nil
        switch target {
        case .toy(let t):
            if t.kind == .food { eat(t) } else { kick(t) }
        case .cursor:
            facingRight = NSEvent.mouseLocation.x > pos.x
            if Settings.shared.followCursor { idle(duration: 0.8) }
            else { doEmote("happy", line: Lines.comeHere.randomElement()) }
        case .wall(let side): startClimb(side: side)
        case .edge(let side): startPeek(side: side)
        case .pet(let p): greet(p)
        case .x: idle()
        }
    }

    private func updateAir(_ dt: Double) {
        let g = Physics.gravity
        let prevY = pos.y
        vel.dy -= g * CGFloat(dt)
        vel.dx *= CGFloat(pow(0.8, dt))
        var nx = pos.x + vel.dx * CGFloat(dt)
        var ny = pos.y + vel.dy * CGFloat(dt)
        let vf = World.shared.screenFrame(containing: pos)

        // Side walls.
        if vel.dx != 0 {
            let dir: CGFloat = vel.dx > 0 ? 1 : -1
            let probeY = clamp(ny + 12, vf.minY + 1, vf.maxY - 1)
            if !World.shared.isOpen(CGPoint(x: nx + dir * halfWidth, y: probeY)) {
                let impact = abs(vel.dx)
                if thrown && Settings.shared.climbWalls && impact > 500 && chance(0.2) && ny < vf.maxY - spriteHeight {
                    pos = CGPoint(x: pos.x, y: ny)
                    startClimb(side: Int(dir))
                    say("Gotcha!")
                    return
                }
                vel.dx = -vel.dx * 0.55
                nx = pos.x
                facingRight = vel.dx > 0
                if impact > 700 { Sfx.play(.hurt, volume: 0.36); spawnBurst("sparkleSmall", count: 2); if chance(0.4) { say("Oof!") } }
                spin *= -0.6
            }
        }
        // Ceiling.
        let top = vf.maxY - spriteHeight * 0.9
        if ny > top && vel.dy > 0 {
            ny = top
            vel.dy = -abs(vel.dy) * 0.35
        }
        pos = CGPoint(x: nx, y: ny)

        // Floor / platforms (only while descending: platforms are one-way).
        if vel.dy <= 0 {
            let clearance = displaySize + 10
            var gr = World.shared.ground(x: pos.x, below: prevY, clearance: clearance, useWindows: Settings.shared.walkOnWindows)
            if gr == nil, let f = World.shared.visibleFrames.first(where: { $0.minX <= pos.x && pos.x <= $0.maxX && pos.y < $0.minY && pos.y > $0.minY - 600 }) {
                gr = (f.minY, nil)
            }
            if let gr, pos.y <= gr.y {
                land(on: gr)
                return
            }
        }
        // Animation.
        if thrown { play(anim.name == "drag" ? "drag" : "fall") }
        else if anim.name == "jumpUp" || anim.name == "jumpDown" { play(vel.dy > 0 ? "jumpUp" : "jumpDown") }
        else { play("fall") }
        if spin != 0 { rotation += spin * CGFloat(dt) }
        else { rotation += (0 - rotation) * CGFloat(min(1, dt * 6)); if abs(rotation) < 0.01 { rotation = 0; pivot = .zero } }
        squash += (1 - squash) * CGFloat(min(1, dt * 6))

        // Safety net: fell out of the world.
        let lowest = World.shared.visibleFrames.map(\.minY).min() ?? 0
        if pos.y < lowest - 300 { respawn() }
    }

    private func land(on gr: (y: CGFloat, window: CGWindowID?)) {
        let impact = -vel.dy
        pos.y = gr.y
        if thrown && impact > 1500 && bounces < 2 {
            bounces += 1
            vel.dy = impact * 0.33
            vel.dx *= 0.7
            squash = 0.72
            spawnDust()
            Sfx.play(.hurt, volume: 0.36)
            return
        }
        onGround = true
        platform = gr.window
        platformFrame = gr.window.flatMap { World.shared.frame(of: $0) }
        vel = .zero
        spin = 0
        rotation = 0
        pivot = .zero
        if impact > 650 { spawnDust() }
        let wasThrown = thrown
        let wasDizzy = dizzy
        thrown = false
        dizzy = false
        bounces = 0
        if wasThrown && (impact > 1250 || wasDizzy) {
            afterLanding = nil
            knockOut(line: Lines.ko.randomElement())
            return
        }
        squash = impact > 400 ? 0.78 : 0.9
        setState(.landing, duration: 0.28) { [weak self] in
            guard let self else { return }
            if wasDizzy { self.doEmote("dizzy") }
            else if wasThrown && chance(0.6) { self.doEmote("excited") }
            else { self.decide() }
        }
        play("land", restart: true)
    }

    func respawn() {
        let vf = NSScreen.main?.visibleFrame ?? World.shared.visibleFrames.first ?? .zero
        respawnAt(CGPoint(x: CGFloat(rnd(Double(vf.minX + 100)...Double(max(vf.minX + 101, vf.maxX - 100)))), y: vf.maxY - spriteHeight))
    }

    /// Drops in from `p` (used on launch and when she ends up off-screen).
    func respawnAt(_ p: CGPoint) {
        pos = p
        vel = .zero
        onGround = false
        platform = nil
        thrown = false
        if flightOnly { startFlying(.roam, legs: 1, line: ""); return }
        setState(.air)
        play("fall")
    }

    private func updateClimb(_ dt: Double) {
        let vf = World.shared.screenFrame(containing: CGPoint(x: pos.x - CGFloat(climbSide) * 4, y: pos.y))
        pos.x = climbSide < 0 ? vf.minX : vf.maxX
        pos.y += 38 * sizeFactor * CGFloat(Settings.shared.speed) * CGFloat(dt)
        let reachedTop = pos.y + spriteWidth * 0.5 > vf.maxY - 6
        if reachedTop || stateTime >= stateDuration {
            let side = CGFloat(climbSide)
            pos.x -= side * (halfWidth + 4)
            vel = chance(0.5) ? CGVector(dx: -side * CGFloat(rnd(220...380)), dy: CGFloat(rnd(150...420)))
                              : CGVector(dx: -side * 60, dy: 0)
            say(vel.dy > 0 ? "Wheee!" : "Whoa!", duration: 1.5)
            onGround = false
            thrown = vel.dy > 0
            setState(.air)
            play("fall")
        }
    }

    private func updateEmote(_ dt: Double) {
        if state == .emote { stickToGround() }
        guard state == .emote || state == .eat, let e = emote else {
            if stateTime >= stateDuration { finishState() }
            return
        }
        let t = CGFloat(stateTime)
        let s = sizeFactor
        offset = .zero
        if state == .emote { rotation = 0 }
        switch e.motion {
        case .none: break
        case .bob: offset.y = abs(sin(t * 6)) * 4 * s
        case .bounce:
            offset.y = abs(sin(t * 9)) * 9 * s
            squash = 1 + 0.05 * sin(t * 18)
        case .shake: offset.x = sin(t * 55) * 2.5 * s
        case .sway: rotation = sin(t * 3) * 0.07; pivot = .zero
        case .wobble: rotation = sin(t * 8) * 0.06; pivot = .zero
        case .breathe: squash = 1 + 0.02 * sin(t * 2.5)
        case .jitter:
            offset.x = sin(t * 30) * 1.5 * s
            offset.y = abs(sin(t * 15)) * 2 * s
        }
        if state == .emote, !activityLines.isEmpty, ready("activityLine", 8), chance(0.4) { say(activityLines) }
        if let p = e.particle, e.rate > 0 {
            emoteAcc += dt * e.rate
            while emoteAcc >= 1 {
                emoteAcc -= 1
                spawnEffect(p)
            }
        }
        if state == .emote && stateTime >= stateDuration { finishState() }
    }

    private func updateKO(_ dt: Double) {
        stickToGround()
        switch koPhase {
        case 0:
            if animTime >= anim.duration { koPhase = 1; stateTime = 0; play("ko", restart: true) }
        case 1:
            emoteAcc += dt * 2.2
            if emoteAcc >= 1 { emoteAcc = 0; spawnEffect("swirl"); if chance(0.5) { spawnEffect("starSmall") } }
            if stateTime > 1.8 { koPhase = 2; stateTime = 0; play("recover", restart: true) }
        default:
            if animTime >= anim.duration + 0.25 {
                if chance(0.5) { say(["I'm okay!", "Phew…", "Hehe, I'm fine!"].randomElement()!) }
                decide()
            }
        }
    }

    private func updateSleep(_ dt: Double) {
        stickToGround()
        zzAcc += dt
        if zzAcc > 1.4 { zzAcc = 0; spawnEffect("zz") }
        if energy >= 99 || stateTime > 900 || canEvolve || isDevolving {
            wakeUp(line: Lines.greeting())
        }
    }

    // MARK: Dragging

    func mouseDown(at m: CGPoint) {
        if bubbleRect().contains(CGPoint(x: m.x - window.frame.minX, y: m.y - window.frame.minY)) && spritePixel(at: m) == nil {
            bubble = nil
            return
        }
        pressing = true
        dragging = false
        pressStart = m
        grabOffset = pos - m
        dragSamples = [(now, m)]
    }

    func mouseDragged(to m: CGPoint) {
        guard pressing else { return }
        if !dragging && m.distance(to: pressStart) > 4 { startDrag() }
    }

    func mouseUp(at m: CGPoint, clickCount: Int) {
        guard pressing else { return }
        pressing = false
        if dragging { release() } else { clicked(at: m, count: clickCount) }
    }

    private func startDrag() {
        dragging = true
        flyingWhenGrabbed = state == .fly
        if state == .sleep { say("Huh?! Put me down!") } else { say(Lines.drag, chance: 0.45) }
        chase = nil
        onGround = false
        platform = nil
        platformFrame = nil
        vel = .zero
        spin = 0
        setState(.dragged)
        play("drag")
        Sfx.play(.pickup, volume: 0.38)
    }

    private func updateDrag(_ dt: Double) {
        let m = NSEvent.mouseLocation
        pos = m + grabOffset
        let t = now
        dragSamples.append((t, m))
        dragSamples.removeAll { t - $0.0 > 0.12 }
        let v = dragVelocity()
        // Swing like a pendulum from the grab point.
        let target = clamp(-v.dx * 0.0006, -0.75, 0.75)
        rotation += (target - rotation) * CGFloat(min(1, dt * 10))
        pivot = m - pos
        // Shaking makes her dizzy.
        if abs(v.dx) > 900 {
            let dir: CGFloat = v.dx > 0 ? 1 : -1
            if dir != shakeDir { shakeTimes.append(t); shakeDir = dir }
        }
        shakeTimes.removeAll { t - $0 > 1.3 }
        if shakeTimes.count >= 4 {
            dizzy = true
            if ready("shaken", 2.5) { say(Lines.shaken.randomElement()!); spawnEffect("swirl") }
        }
        if !pressing { release() }
    }

    private func dragVelocity() -> CGVector {
        guard let first = dragSamples.first, let last = dragSamples.last, last.0 - first.0 > 0.005 else { return .zero }
        let dt = CGFloat(last.0 - first.0)
        return CGVector(dx: (last.1.x - first.1.x) / dt, dy: (last.1.y - first.1.y) / dt)
    }

    private func release() {
        dragging = false
        var v = dragVelocity()
        let speed = hypot(v.dx, v.dy)
        let cap: CGFloat = 2800
        if speed > cap { v.dx *= cap / speed; v.dy *= cap / speed }
        vel = v
        // She can fly: usually she just keeps flying, or catches herself when dropped from high up.
        let wasFlying = flyingWhenGrabbed
        flyingWhenGrabbed = false
        if flightOnly {
            vel = CGVector(dx: v.dx * 0.2, dy: v.dy * 0.2)
            if dizzy { doEmote("dizzy", then: { [weak self] in self?.startFlying(.roam, legs: 1, line: "") }) }
            else { startFlying(.roam, legs: 1, line: "") }
            maintainFlight()
            return
        }
        let h = displaySize
        if canFly && !dizzy && (wasFlying ? (speed < 1800 || chance(0.4)) : (heightAboveGround > h * 2 && chance(0.35))) {
            vel = CGVector(dx: v.dx * 0.35, dy: v.dy * 0.35)
            startFlying(.roam, legs: Int.random(in: 1...2),
                        line: wasFlying ? (speed > 900 ? "Wheee!" : "") : Lines.catchSelf.randomElement())
            return
        }
        thrown = speed > 300
        spin = speed > 1700 ? -v.dx * 0.004 : 0
        setState(.air)
        play(thrown ? "drag" : "fall")
        if speed > 1300 { say(Lines.thrown.randomElement()!, duration: 1.4) }
    }

    // MARK: Touch

    func clicked(at m: CGPoint, count: Int) {
        if state == .sleep { wakeUp(grumpy: energy < 50); return }
        if state == .fly && !flightOnly { flyClicked(count: count); return }
        if state == .ko || state == .air { return }
        if state == .climb {
            stateDuration = 0   // let go on the next frame
            say("Eek!", duration: 1.2)
            return
        }
        let t = now
        clickTimes.append(t)
        clickTimes.removeAll { t - $0 > 4 }
        if count >= 2 && (onGround || flightOnly) {
            jump()
            say(["Hup!", "Yay!", "Boing!"].randomElement()!, duration: 1.2)
            return
        }
        let n = clickTimes.count
        if n >= 10 {
            clickTimes.removeAll()
            knockOut(line: "That's it, I'm done!")
            return
        }
        if n >= 6 {
            happiness = max(0, happiness - 2)
            doEmote("annoyed")
            return
        }
        // Head pat vs. poke.
        if let hit = spritePixel(at: m), CGFloat(hit.y) < CGFloat(hit.frame.height) * 0.42 {
            happiness = min(100, happiness + 2)
            doEmote(chance(0.5) ? "bliss" : "love")
            spawnBurst("heartSmall", count: 2)
            Sfx.play(.pet, volume: 0.34)
        } else {
            happiness = min(100, happiness + 1)
            doEmote("click")
        }
    }

    func petted() {
        happiness = min(100, happiness + 3)
        spawnBurst("heart", count: 1)
        if state != .sleep { Sfx.play(.pet, volume: 0.34) }
        if state == .sleep {
            if chance(0.3) { say("*purr*…") }
            return
        }
        if state == .fly && !flightOnly {
            flyPause = max(flyPause, 1.2)
            spawnBurst("heartSmall", count: 2)
            return
        }
        guard isCalm || state == .emote || flightOnly else { return }
        if state == .emote, let e = emote, e.anim == "bliss" || e.anim == "love" {
            stateDuration = stateTime + 1.6
        } else {
            doEmote(chance(0.5) ? "bliss" : "love")
        }
    }

    func scrolled(dy: CGFloat, resize: Bool) {
        if resize {
            Settings.shared.size += Double(dy) * 0.6
            return
        }
        scrollAccum += abs(dy)
        if scrollAccum > 14 {
            scrollAccum = 0
            happiness = min(100, happiness + 1)
            if state == .sleep { wakeUp(line: "Hehe… that tickles…"); return }
            if state != .emote || emote?.anim != "laugh" { doEmote("laugh") } else { stateDuration = stateTime + 1.5 }
        }
    }

    // MARK: Particles

    func spawnEffect(_ name: String) {
        let s = sizeFactor
        let h = displaySize
        var p = Particle(effect: name, text: nil, pos: .zero, vel: .zero, life: 1.2, maxLife: 1.2, size: 22 * s)
        switch name {
        case "heart", "heartLight", "heartSmall":
            p.pos = CGPoint(x: CGFloat(rnd(-0.3...0.3)) * h, y: h * CGFloat(rnd(0.7...0.95)))
            p.vel = CGVector(dx: CGFloat(rnd(-20...20)), dy: CGFloat(rnd(45...80)) * s)
            p.size = (name == "heartSmall" ? 16 : 22) * s
            p.wiggle = 3
            p.life = 1.5
        case "sparkle", "sparkleSmall", "starSmall":
            p.pos = CGPoint(x: CGFloat(rnd(-0.45...0.45)) * h, y: h * CGFloat(rnd(0.2...1.0)))
            p.vel = CGVector(dx: CGFloat(rnd(-12...12)), dy: CGFloat(rnd(5...25)))
            p.size = (name == "sparkle" ? 20 : 14) * s
            p.spin = CGFloat(rnd(-2...2))
            p.life = 0.8
        case "zz":
            p.pos = CGPoint(x: (facingRight ? 1 : -1) * h * 0.25, y: h * 0.45)
            p.vel = CGVector(dx: (facingRight ? 1 : -1) * 14 * s, dy: 26 * s)
            p.size = 20 * s
            p.wiggle = 4
            p.life = 2.4
        case "anger":
            p.pos = CGPoint(x: h * CGFloat(rnd(0.15...0.35)) * (chance(0.5) ? 1 : -1), y: h * 0.85)
            p.vel = .zero
            p.size = 24 * s
            p.life = 0.8
        case "sweat":
            p.pos = CGPoint(x: h * 0.28 * (chance(0.5) ? 1 : -1), y: h * 0.75)
            p.vel = CGVector(dx: 0, dy: -20 * s)
            p.gravity = 60
            p.size = 16 * s
            p.life = 1.0
        case "note":
            p.pos = CGPoint(x: h * CGFloat(rnd(0.25...0.45)) * (chance(0.5) ? 1 : -1), y: h * CGFloat(rnd(0.4...0.8)))
            p.vel = CGVector(dx: CGFloat(rnd(-10...10)), dy: 40 * s)
            p.size = 20 * s
            p.wiggle = 6
            p.life = 1.6
        case "swirl":
            p.pos = CGPoint(x: CGFloat(rnd(-8...8)) * s, y: spriteHeight * 0.95)
            p.vel = CGVector(dx: 0, dy: 8)
            p.size = 26 * s
            p.spin = 6
            p.life = 0.9
        case "smoke":
            p.size = 30 * s
            p.life = 0.55
        default: break
        }
        particles.append(Particle(effect: p.effect, text: p.text, pos: p.pos, vel: p.vel, life: p.life, maxLife: p.life,
                                  size: p.size, angle: p.angle, spin: p.spin, gravity: p.gravity, wiggle: p.wiggle))
        if particles.count > 40 { particles.removeFirst(particles.count - 40) }
    }

    func spawnBurst(_ name: String, count: Int) {
        for _ in 0..<count { spawnEffect(name) }
    }

    func spawnDust() {
        let s = sizeFactor
        for dir in [-1.0, 1.0] {
            particles.append(Particle(effect: "puff", text: nil, pos: CGPoint(x: CGFloat(dir) * 14 * s, y: 6),
                                      vel: CGVector(dx: CGFloat(dir) * 70 * s, dy: 12), life: 0.5, maxLife: 0.5, size: 26 * s))
        }
    }

    private func updateParticles(_ dt: Double) {
        guard !particles.isEmpty else { return }
        for i in particles.indices {
            particles[i].life -= dt
            particles[i].vel.dy -= particles[i].gravity * CGFloat(dt)
            particles[i].pos.x += particles[i].vel.dx * CGFloat(dt)
            particles[i].pos.y += particles[i].vel.dy * CGFloat(dt)
            particles[i].angle += particles[i].spin * CGFloat(dt)
        }
        particles.removeAll { $0.life <= 0 }
    }

    // MARK: Bubble geometry (view coordinates)

    static let bubbleFont: NSFont = {
        let base = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        return NSFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: 12.5) ?? base
    }()

    func bubbleTextSize() -> CGSize {
        guard let b = bubble else { return .zero }
        let attr = NSAttributedString(string: b.text, attributes: [.font: Pet.bubbleFont])
        let r = attr.boundingRect(with: CGSize(width: 170, height: 200), options: [.usesLineFragmentOrigin])
        return CGSize(width: ceil(r.width), height: ceil(r.height))
    }

    func bubbleRect() -> CGRect {
        guard bubble != nil else { return .null }
        let ts = bubbleTextSize()
        let w = ts.width + 20, h = ts.height + 12
        let headTop = footLocal.y + min(spriteHeight, displaySize * 1.1) + offset.y + 14
        var x = footLocal.x + offset.x - w / 2
        x = clamp(x, 4, canvasSize.width - w - 4)
        return CGRect(x: x, y: min(headTop, canvasSize.height - h - 4), width: w, height: h)
    }
}

enum Physics {
    static let gravity: CGFloat = 2400
}
