import AppKit

private final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey defaultName: String) -> Any? { values[defaultName] }
    override func data(forKey defaultName: String) -> Data? { values[defaultName] as? Data }
    override func set(_ value: Any?, forKey defaultName: String) { values[defaultName] = value }
}

private func require(_ condition: @autoclosure () -> Bool, _ message: String = "", line: UInt = #line) {
    if !condition() {
        print("FAIL at line \(line): \(message)")
        fflush(stdout)
        exit(1)
    }
}

@main struct PetManagerTests {
    static func main() throws {
        _ = NSApplication.shared
        // Keep these simulations independent of the user's live follow/flight
        // preferences. Volatile defaults never change the saved app settings.
        UserDefaults.standard.setVolatileDomain([
            "followCursor": false, "canFly": false, "walkOnWindows": false,
            "reactToCursor": false, "sounds": false,
        ], forName: UserDefaults.argumentDomain)
        World.shared.screenFrames = { [CGRect(x: 0, y: 0, width: 1200, height: 800)] }
        let original = try SpriteLibrary.load(configURL: URL(fileURLWithPath: "Resources/pet.json"))
        let whitemon = try SpriteLibrary.load(configURL: URL(fileURLWithPath: "Resources/whitemon.json"))
        let whitemon2 = try SpriteLibrary.load(configURL: URL(fileURLWithPath: "Resources/whitemon2.json"))
        let whitemon3 = try SpriteLibrary.load(configURL: URL(fileURLWithPath: "Resources/whitemon3.json"))
        let blonde = try SpriteLibrary.load(configURL: URL(fileURLWithPath: "Resources/blonde.json"))
        let defaults = MemoryDefaults()
        let manager = PetManager(defaults: defaults, presentsWindows: false)
        manager.start(lib: original, whitemon: whitemon, whitemon2: whitemon2, whitemon3: whitemon3, blonde: blonde)
        require(manager.pets.count == 1 && manager.pets[0].species == "mochi")
        let originalID = manager.pets[0].id
        let summon = manager.menu(for: nil).items.first { $0.title.contains("Summon Whitemon") }!
        require(summon.isEnabled && summon.keyEquivalent == "t")
        (summon.representedObject as! MenuAction).handler()
        require(manager.pets.count == 2 && manager.pets[0].id == originalID)
        let egg = manager.pets[1]
        require(egg.species == "whitemon" && egg.lib === whitemon)
        require(manager.menu(for: egg).items.contains { $0.title.contains("Call Whitemon Here") })
        manager.toggleHidden()
        manager.summonWhitemon()
        require(!manager.hidden && manager.pets.count == 2 && manager.pets[1] === egg)
        while manager.pets.count < 6 { manager.spawn(name: "Legacy friend", hue: 2.3) }
        require(manager.pets.count == 6)
        manager.summonWhitemon()
        require(manager.pets.count == 6, "Recall must work without duplicating at capacity")
        egg.name = "Little Egg"
        egg.hunger = 61
        manager.save()
        let restored = PetManager(defaults: defaults, presentsWindows: false)
        restored.start(lib: original, whitemon: whitemon, whitemon2: whitemon2, whitemon3: whitemon3, blonde: blonde)
        let restoredEgg = restored.pets.first { $0.id == egg.id }!
        require(restoredEgg.species == "whitemon" && restoredEgg.lib === whitemon)
        require(restoredEgg.name == "Little Egg" && abs(restoredEgg.hunger - 61) < 0.1)
        manager.remove(egg)
        manager.spawn(name: "Legacy friend", hue: 2.3)
        let full = manager.menu(for: nil).items.first { $0.title.contains("Summon Whitemon") }!
        require(!full.isEnabled)
        manager.summonWhitemon()
        require(manager.pets.count == 6 && !manager.pets.contains { $0.species == "whitemon" })
        manager.remove(manager.pets.last!)
        manager.summonWhitemon()
        require(manager.pets.count == 6 && manager.pets.last!.species == "whitemon")
        print("PASS: summon menu, contextual recall, hidden pets, six-pet limit, species/rename/needs restoration")
        try sizing(whitemon2, configName: "whitemon2")
        try sizing(whitemon3, configName: "whitemon3")
        evolution(original, whitemon, whitemon2, whitemon3, blonde)
        devolution(original, whitemon, whitemon2, whitemon3, blonde)
        standardActions(original, whitemon, whitemon2, whitemon3, blonde)
        standardActions(original, whitemon, whitemon2, whitemon3, blonde, species: "blonde")
        characterSummoning(original, whitemon, whitemon2, whitemon3, blonde)
    }

    static func characterSummoning(_ original: SpriteLibrary, _ first: SpriteLibrary, _ second: SpriteLibrary, _ third: SpriteLibrary, _ blonde: SpriteLibrary) {
        let defaults = MemoryDefaults()
        func launch() -> PetManager {
            let manager = PetManager(defaults: defaults, presentsWindows: false)
            manager.start(lib: original, whitemon: first, whitemon2: second, whitemon3: third, blonde: blonde)
            return manager
        }
        let manager = launch()
        let cute = manager.pets[0]
        for context in [nil, cute] as [Pet?] {
            let menu = manager.menu(for: context)
            require(!menu.items.contains { $0.title == "Add a Friend" })
            require(menu.items.contains { $0.title == "Call Cute Girl Here 🎀" })
            let summon = menu.items.first { $0.title == "Summon Blonde Girl 🌼" }!
            require(summon.isEnabled)
        }
        let summon = manager.menu(for: cute).items.first { $0.title == "Summon Blonde Girl 🌼" }!
        (summon.representedObject as! MenuAction).handler()
        let girl = manager.pets.last!
        require(girl.species == "blonde" && girl.lib === blonde && girl.lib.hue == 0)
        require(manager.pets.count == 2 && girl.lib.evolution == nil)
        girl.name = "Luna"; girl.hunger = 63; girl.energy = 72; girl.happiness = 85
        girl.setState(.sleep); girl.play("sleep")
        manager.toggleHidden()
        manager.summon(.blondeGirl)
        require(!manager.hidden && manager.pets.count == 2 && manager.pets.last === girl && girl.state != .sleep)
        manager.summon(.cuteGirl)
        require(manager.pets.count == 2 && manager.pets[0] === cute)
        manager.save()
        let restored = launch()
        let savedGirl = restored.pets.first { $0.id == girl.id }!
        require(savedGirl.species == "blonde" && savedGirl.lib === blonde && savedGirl.name == "Luna")
        require(abs(savedGirl.hunger - 63) < 0.1 && abs(savedGirl.energy - 72) < 0.1 && abs(savedGirl.happiness - 85) < 0.1)
        manager.remove(cute)
        require(manager.menu(for: girl).items.contains { $0.title == "Summon Cute Girl 🎀" && $0.isEnabled })
        manager.summon(.cuteGirl)
        require(manager.pets.last!.species == "mochi" && manager.pets.last!.lib === original)
        manager.remove(girl)
        while manager.pets.count < 6 { manager.spawn(name: "Old friend", hue: 2.3) }
        require(manager.menu(for: nil).items.contains { $0.title == "Summon Blonde Girl 🌼" && !$0.isEnabled })
        manager.summon(.blondeGirl)
        require(manager.pets.count == 6 && !manager.pets.contains { $0.species == "blonde" })
        manager.summon(.cuteGirl)
        require(manager.pets.count == 6, "Legacy tinted friends count as the same cute character")
        manager.remove(manager.pets.last!)
        manager.summon(.blondeGirl)
        require(manager.pets.count == 6 && manager.pets.last!.lib === blonde)
        manager.summon(.blondeGirl)
        require(manager.pets.count == 6, "Blonde recall works at capacity")
        print("PASS: both girls summon/recall from both menus, wake, unhide, restore identity/needs, dismiss/resummon and respect capacity")
    }

    static func sizing(_ scaled: SpriteLibrary, configName: String) throws {
        let resource = URL(fileURLWithPath: "Resources/\(configName).json")
        var config = try JSONSerialization.jsonObject(with: Data(contentsOf: resource)) as! [String: Any]
        config["sizeFactor"] = 1.0
        // Relative sheets are resolved against the fixture's resource-directory symlink.
        let dir = URL(fileURLWithPath: "build/size-validation")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for file in try FileManager.default.contentsOfDirectory(atPath: "Resources") where file.hasSuffix(".png") {
            let target = dir.appendingPathComponent(file)
            if !FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.createSymbolicLink(at: target, withDestinationURL: resource.deletingLastPathComponent().appendingPathComponent(file))
            }
        }
        let fixture = dir.appendingPathComponent("normal.json")
        try JSONSerialization.data(withJSONObject: config).write(to: fixture)
        let normal = try SpriteLibrary.load(configURL: fixture)
        let small = Pet(name: "Size test", lib: normal, at: CGPoint(x: 500, y: 250))
        let big = Pet(name: "Size test", lib: scaled, at: small.pos)
        let factor = scaled.sizeFactor
        require(abs(big.displaySize - small.displaySize * factor) < 0.001 && abs(big.halfWidth - small.halfWidth * factor) < 0.001)
        require(big.canvasSize.width > small.canvasSize.width && big.canvasSize.height > small.canvasSize.height)
        for name in scaled.animations.keys {
            small.play(name); big.play(name)
            for i in big.anim.frames.indices {
                small.animTime = (Double(i) + 0.1) / small.anim.fps
                big.animTime = (Double(i) + 0.1) / big.anim.fps
                let (_, a, _) = small.spriteGeometry()
                let (transform, b, frame) = big.spriteGeometry()
                require(abs(b.width - a.width * factor) < 0.001 && abs(b.height - a.height * factor) < 0.001)
                require(CGRect(origin: .zero, size: big.canvasSize).contains(b.applying(transform)), "Larger frame fits canvas: \(name)")
                // A visible pixel must still map back correctly at the configured size, on either facing.
                let index = frame.mask.firstIndex { $0 > 200 }!
                let px = index % frame.width, py = index / frame.width
                for right in [false, true] {
                    big.facingRight = right
                    let (t, rect, _) = big.spriteGeometry()
                    let local = CGPoint(x: rect.minX + (CGFloat(px) + 0.5) / CGFloat(frame.width) * rect.width,
                                        y: rect.maxY - (CGFloat(py) + 0.5) / CGFloat(frame.height) * rect.height).applying(t)
                    let global = CGPoint(x: local.x + big.window.frame.minX, y: local.y + big.window.frame.minY)
                    let hit = big.spritePixel(at: global)
                    require(hit?.x == px && hit?.y == py, "Scaled hit testing: \(name)")
                }
            }
        }
        print("PASS: \(factor)× geometry, collision width, canvas containment and mirrored hit coordinates for all 480 frames")
    }

    /// Plays the pet at 60 steps a second with its needs held steady, until `done` or `seconds` have passed.
    static func play(_ pet: Pet, needs: (Double, Double, Double), seconds: Double, until done: () -> Bool = { false }) {
        for _ in 0..<Int(seconds * 60) where !done() {
            (pet.hunger, pet.energy, pet.happiness) = needs
            pet.update(dt: 1.0 / 60)
        }
    }

    static func evolution(_ original: SpriteLibrary, _ whitemon: SpriteLibrary, _ whitemon2: SpriteLibrary, _ whitemon3: SpriteLibrary, _ blonde: SpriteLibrary) {
        let defaults = MemoryDefaults()
        func launch() -> PetManager {
            let m = PetManager(defaults: defaults, presentsWindows: false)
            m.start(lib: original, whitemon: whitemon, whitemon2: whitemon2, whitemon3: whitemon3, blonde: blonde)
            return m
        }
        let manager = launch()
        require(manager.pets[0].hunger == 80 && manager.pets[0].evolutionProgress == nil, "The original pet is unchanged")
        manager.summonWhitemon()
        let pet = manager.pets[1], id = pet.id
        let initialSize = pet.displaySize
        require(pet.hunger == 10 && pet.energy == 20 && pet.happiness == 10, "A new Whitemon starts low")
        require(manager.menu(for: pet).items.contains { $0.title.contains("Evolves when all three reach 90%") })

        for almost in [(89.9, 100.0, 100.0), (100.0, 89.9, 100.0), (100.0, 100.0, 89.9)] {
            play(pet, needs: almost, seconds: 60)
            require(pet.species == "whitemon" && pet.lib === whitemon, "Every need must reach 90%")
        }
        play(pet, needs: (90, 90, 90), seconds: 180) { pet.species == "whitemon2" }
        require(pet.species == "whitemon2" && pet.lib === whitemon2 && pet.id == id, "Evolves in place at 90%; state=\(pet.state), grounded=\(pet.onGround), ready=\(pet.canEvolve), position=\(pet.pos), screens=\(World.shared.visibleFrames)")
        require(abs(pet.displaySize - initialSize * whitemon2.sizeFactor / whitemon.sizeFactor) < 0.001, "Evolution applies the species size factor immediately")
        require(pet.name == "Whitemon 2" && manager.pets.count == 2 && pet.evolutionProgress != nil)
        require(pet.hunger == 50 && pet.energy == 50 && pet.happiness == 50, "The second stage starts half full")
        require(manager.menu(for: pet).items.contains { $0.title.contains("Evolves when all three reach 90%") })
        require(manager.menu(for: nil).items.contains { $0.title.contains("Call Whitemon 2 Here") })
        manager.summonWhitemon()
        require(manager.pets.count == 2, "Summoning recalls the evolved pet instead of adding another")
        play(pet, needs: (11, 11, 11), seconds: 60)
        require(pet.species == "whitemon2", "Keeps its stage while every need stays above 10%")

        // Already saved by evolving, without an explicit save.
        let again = launch().pets[1]
        require(again.species == "whitemon2" && again.lib === whitemon2 && again.name == "Whitemon 2" && again.id == id)

        for almost in [(89.9, 100.0, 100.0), (100.0, 89.9, 100.0), (100.0, 100.0, 89.9)] {
            play(pet, needs: almost, seconds: 45)
            require(pet.species == "whitemon2", "The second evolution also requires all three needs")
        }
        play(pet, needs: (90, 90, 90), seconds: 180) { pet.species == "whitemon3" }
        require(pet.species == "whitemon3" && pet.lib === whitemon3 && pet.id == id)
        require(pet.name == "Whitemon 3" && pet.evolutionProgress == nil && !pet.flightOnly)
        require(pet.canFly == Settings.shared.canFly && abs(pet.displaySize - initialSize * 1.2) < 0.001)
        require(pet.hunger > 89 && pet.energy > 89 && pet.happiness > 89, "Needs carry through the second evolution")
        require(manager.menu(for: nil).items.contains { $0.title.contains("Call Whitemon 3 Here") })
        manager.summonWhitemon()
        require(manager.pets.count == 2 && manager.pets[1] === pet, "Recall finds the third form")
        let restoredThird = launch().pets[1]
        require(restoredThird.species == "whitemon3" && restoredThird.lib === whitemon3 && restoredThird.id == id)
        require(restoredThird.state == .air && !restoredThird.flightOnly, "Saved third form uses the same drop-in spawn as the earlier forms")

        // Wakes to evolve, and keeps a chosen name.
        manager.remove(pet)
        manager.summonWhitemon()
        let second = manager.pets.last!
        require(second.species == "whitemon" && second.hunger == 10, "A goodbye starts over from the first stage")
        second.name = "Little Egg"
        play(second, needs: (50, 50, 50), seconds: 30) { second.onGround }
        second.goToSleep()
        play(second, needs: (50, 50, 50), seconds: 60) { second.state == .sleep }
        play(second, needs: (95, 95, 95), seconds: 60) { second.species == "whitemon2" }
        require(second.species == "whitemon2" && second.name == "Little Egg")

        // Every action the app can ask for plays Whitemon 2's own artwork.
        for (key, emote) in emotes { require(second.lib.has(emote.anim), "Whitemon 2 lacks \(key)") }
        require(second.activities.count == Activity.all.count && second.canFly == Settings.shared.canFly)
        play(second, needs: (95, 95, 95), seconds: 180) { second.species == "whitemon3" }
        require(second.species == "whitemon3" && second.name == "Little Egg", "Custom name carries through both evolutions")
        print("PASS: both 90% evolutions, identity/needs/naming, saving, third-stage recall and equal 1.2× evolved size")
    }

    static func devolution(_ original: SpriteLibrary, _ whitemon: SpriteLibrary, _ whitemon2: SpriteLibrary, _ whitemon3: SpriteLibrary, _ blonde: SpriteLibrary) {
        let defaults = MemoryDefaults()
        func launch() -> PetManager {
            let m = PetManager(defaults: defaults, presentsWindows: false)
            m.start(lib: original, whitemon: whitemon, whitemon2: whitemon2, whitemon3: whitemon3, blonde: blonde)
            return m
        }
        let manager = launch()
        func grown(_ species: String, _ name: String, _ needs: (Double, Double, Double) = (60, 60, 60)) -> Pet {
            let p = manager.spawn(name: name, hue: 0, species: species, needs: needs, at: CGPoint(x: 600, y: 200))
            play(p, needs: needs, seconds: 20) { p.onGround && p.isCalm }
            return p
        }

        // Any one need reaching 10% sends either later stage back to the first, which starts over.
        for (species, name) in [("whitemon2", "Whitemon 2"), ("whitemon3", "Whitemon 3")] {
            for low in [(10.0, 60.0, 60.0), (60.0, 10.0, 60.0), (60.0, 60.0, 10.0)] {
                let pet = grown(species, name), id = pet.id
                require(manager.menu(for: pet).items.contains { $0.title.contains("Back to Whitemon if any drops to 10%") })
                play(pet, needs: low, seconds: 120) { pet.species == "whitemon" }
                require(pet.species == "whitemon" && pet.lib === whitemon && pet.id == id, "\(name) devolves at \(low); state=\(pet.state)")
                require(pet.name == "Whitemon" && pet.hunger == 10 && pet.energy == 20 && pet.happiness == 10, "Starts over with low needs")
                require(abs(pet.displaySize - CGFloat(Settings.shared.size)) < 0.001, "Back to the first stage's size")
                require(pet.evolutionProgress != nil && !pet.isDevolving, "The first stage has nothing lower to fall to")
                require(!manager.menu(for: pet).items.contains { $0.title.contains("Back to") })
                let saved = launch().pets.last!
                require(saved.species == "whitemon" && saved.id == id, "Saved without an explicit save")
                manager.remove(pet)
            }
        }

        // However full it was, the second stage is not skipped: it has to be raised again.
        let full = grown("whitemon", "Whitemon", (70, 97, 95))
        manager.toys.spawnFood(ToyManager.foods[0], near: full.pos)
        for _ in 0..<(120 * 60) where full.species == "whitemon" { manager.toys.update(dt: 1.0 / 60); full.update(dt: 1.0 / 60) }
        require(full.species == "whitemon2", "A last snack evolves it")
        for _ in 0..<(10 * 60 * 60) { full.update(dt: 1.0 / 60) }
        require(full.species == "whitemon2", "Stays in the second stage until raised to 90% again")
        play(full, needs: (90, 90, 90), seconds: 180) { full.species == "whitemon3" }
        require(full.species == "whitemon3" && full.hunger > 89, "The third stage keeps the needs it earned")
        manager.remove(full)

        // The whole circle: 3 → 1 → 2 → 3, keeping a chosen name.
        let pet = grown("whitemon3", "Little Egg")
        play(pet, needs: (5, 60, 60), seconds: 120) { pet.species == "whitemon" }
        require(pet.species == "whitemon" && pet.name == "Little Egg")
        play(pet, needs: (0, 30, 0), seconds: 60)
        require(pet.species == "whitemon", "The first stage stays put at zero")
        play(pet, needs: (90, 90, 90), seconds: 180) { pet.species == "whitemon2" }
        play(pet, needs: (90, 90, 90), seconds: 180) { pet.species == "whitemon3" }
        require(pet.species == "whitemon3" && pet.name == "Little Egg", "Grows all the way up again")

        // Wakes up to devolve.
        play(pet, needs: (50, 50, 50), seconds: 60) { pet.onGround && pet.isCalm }
        pet.goToSleep()
        play(pet, needs: (50, 50, 50), seconds: 60) { pet.state == .sleep }
        play(pet, needs: (10, 50, 50), seconds: 60) { pet.species == "whitemon" }
        require(pet.species == "whitemon", "Devolves even if it was asleep")
        manager.remove(pet)

        // Feeding rescues it, even once it has started to fade.
        let hungry = grown("whitemon3", "Whitemon 3")
        hungry.hunger = 9
        hungry.decide()
        require(hungry.state == .emote && hungry.anim.name == "dizzy", "Fades before it devolves")
        manager.toys.spawnFood(ToyManager.foods[0], near: hungry.pos)
        for _ in 0..<(60 * 60) where hungry.hunger < 30 { manager.toys.update(dt: 1.0 / 60); hungry.update(dt: 1.0 / 60) }
        require(hungry.species == "whitemon3" && hungry.hunger > 30, "Food in time keeps the stage; hunger=\(hungry.hunger)")

        // A long break with the app closed leaves something to spare.
        (hungry.hunger, hungry.energy, hungry.happiness) = (60, 60, 60)
        manager.save()
        defaults.set(Date().addingTimeInterval(-12 * 3600), forKey: "savedAt")
        let back = launch().pets.last!
        require(back.species == "whitemon3" && back.happiness >= 20, "Closing the app never costs a stage")
        require(!back.isDevolving && back.hunger == 20)
        manager.remove(hungry)

        // Left alone, it rests by itself: hunger or happiness runs out, never energy.
        let alone = grown("whitemon3", "Whitemon 3", (90, 90, 90))
        var lowest = 100.0, minutes = 0.0
        while alone.species == "whitemon3" && minutes < 300 {
            alone.update(dt: 1.0 / 20)
            minutes += 1.0 / 1200
            if alone.species == "whitemon3" { lowest = min(lowest, alone.energy) }
        }
        require(alone.species == "whitemon" && lowest > 10, "Neglect devolves it through hunger; energy fell to \(lowest)")
        print("PASS: stages 2 and 3 fall back at 10% on any need, start over, regrow, wake, save, and can be rescued with food")
        print("      neglected from 90%, it fell back after \(Int(minutes)) minutes")
    }

    static func standardActions(_ original: SpriteLibrary, _ first: SpriteLibrary, _ second: SpriteLibrary, _ third: SpriteLibrary, _ blonde: SpriteLibrary, species: String = "whitemon3") {
        let manager = PetManager(defaults: MemoryDefaults(), presentsWindows: false)
        manager.start(lib: original, whitemon: first, whitemon2: second, whitemon3: third, blonde: blonde)
        let pet = manager.spawn(name: "Action test", hue: 0, species: species, needs: (70, 70, 70), at: CGPoint(x: 500, y: 300))
        require(!pet.flightOnly && !pet.canFly, "Flying artwork must not force flight physics or override preferences")
        require(pet.state == .air && pet.anim.name == "fall", "Normal drop-in spawn")
        play(pet, needs: (70,70,70), seconds: 5) { pet.onGround }
        require(pet.onGround, "Normal gravity and landing")
        func ground() {
            pet.pos = CGPoint(x: 500, y: 0)
            pet.vel = .zero
            pet.onGround = true
            pet.platform = nil
            pet.afterLanding = nil
            pet.thrown = false
            pet.dizzy = false
            pet.bubble = nil
            pet.idle(duration: 30)
            pet.syncWindow()
        }
        for run in [false, true] {
            ground()
            pet.wander(run: run)
            require(pet.state == (run ? .run : .walk) && pet.anim.name == (run ? "run" : "walk"))
            let start = pet.pos
            play(pet, needs: (70,70,70), seconds: 0.4)
            require(pet.onGround && pet.pos.y == start.y && abs(pet.pos.x-start.x) > 1,
                    "Walk/run retain floor movement while the art flaps or dashes")
            let frame = pet.currentFrame
            let bottom = frame.mask.lastIndex(where: { $0 > 32 })! / frame.width + 1
            let visualGap = (CGFloat(frame.height-bottom)-frame.anchorY)*frame.scale*pet.pointScale
            if species == "whitemon3" { require(visualGap > 8, "Flying artwork floats visibly above the physical floor") }
        }
        ground()
        pet.jump()
        require(pet.state == .air && pet.vel.dy > 0, "Jump remains a physical jump")
        play(pet, needs: (70,70,70), seconds: 5) { pet.onGround }
        require(pet.onGround, "Jump lands normally")

        // A real drag release passes its recorded velocity into the ordinary
        // throw/impact/KO pipeline. Fixed samples avoid depending on wall time.
        ground()
        pet.mouseDown(at: pet.pos)
        pet.mouseDragged(to: CGPoint(x: pet.pos.x+20, y: pet.pos.y+20))
        require(pet.state == .dragged && pet.anim.name == "drag")
        pet.pos = CGPoint(x: 500, y: 45)
        let stamp = now
        pet.dragSamples = [(stamp-0.05, CGPoint(x: 495, y: 112.5)), (stamp, pet.pos)]
        pet.mouseUp(at: pet.pos, clickCount: 1)
        require(pet.state == .air && pet.thrown && pet.vel.dy < -1300, "Throw keeps its release velocity and falls instead of auto-flying")
        play(pet, needs: (70,70,70), seconds: 1) { pet.state == .ko }
        require(pet.state == .ko && pet.anim.name == "hit", "Hard impact triggers fainting")
        var sawFaint = false, sawRecovery = false
        for _ in 0..<300 {
            pet.update(dt: 1.0/60)
            if pet.anim.name == "ko" { sawFaint = true }
            if pet.anim.name == "recover" { sawRecovery = true }
            if sawRecovery && pet.state != .ko { break }
        }
        require(sawFaint && sawRecovery && pet.state != .ko, "Hit, faint and recovery all play in order")

        ground()
        pet.mouseDown(at: pet.pos)
        pet.mouseDragged(to: CGPoint(x: 520, y: 20))
        pet.pos = CGPoint(x: 500, y: 80)
        pet.dragSamples = [(now-0.05, pet.pos),(now,pet.pos)]
        pet.mouseUp(at: pet.pos, clickCount: 1)
        require(pet.state == .air && !pet.thrown && pet.anim.name == "fall", "A gentle drop uses normal fall artwork")
        play(pet, needs: (70,70,70), seconds: 4) { pet.onGround }
        require(pet.onGround && pet.state != .ko, "Gentle drops land without fainting")

        ground()
        pet.startClimb(side: 1)
        require(pet.state == .climb && pet.anim.name == "climb", "Wall climbing remains available")
        ground()
        pet.startPeek(side: -1)
        require(pet.state == .peek && pet.anim.name == "peek")
        ground()
        for action in pet.activities {
            pet.startActivity(action, duration: 2)
            require(pet.anim.name == action.anim)
            play(pet, needs: (70,70,70), seconds: 0.5)
        }
        pet.sitDown(); require(pet.state == .sit)
        pet.lounge(); require(pet.state == .lounge)
        pet.energy = 30
        pet.goToSleep()
        play(pet, needs: (70,30,70), seconds: 3) { pet.state == .sleep }
        require(pet.state == .sleep && pet.anim.name == "sleep")
        pet.wakeUp()
        require(pet.anim.name == "wake")
        ground()
        let food = Toy(kind: .food, glyph: "🍪", size: 33, at: CGPoint(x: 570, y: 0))
        pet.hunger = 30
        pet.startChase(.toy(food), run: true)
        for _ in 0..<600 where pet.state != .eat { pet.update(dt: 1.0/60) }
        require(pet.state == .eat && food.claimedBy === pet && pet.onGround)
        for _ in 0..<180 { pet.update(dt: 1.0/60) }
        require(pet.hunger > 60 && food.removed, "Food interactions remain available")

        var prefs = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        let previousPrefs = prefs
        defer { UserDefaults.standard.setVolatileDomain(previousPrefs, forName: UserDefaults.argumentDomain) }
        prefs["canFly"] = true
        UserDefaults.standard.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
        ground()
        require(pet.canFly, "Separate flying action follows Can Fly setting")
        pet.startFlying(.roam, legs: 2, line: "")
        require(pet.state == .fly && !pet.onGround)
        play(pet, needs: (70,70,70), seconds: 0.5)
        require(["fly","hover"].contains(pet.anim.name))
        require(manager.menu(for: pet).items.contains { $0.title.contains("Land Now") })
        var performed = false
        pet.whenGrounded { performed = true; pet.startActivity(Activity.all[0], duration: 3) }
        require(!performed && pet.afterLanding != nil && pet.flyMode == .land, "Flight can land and queue an ordinary action")
        play(pet, needs: (70,70,70), seconds: 30) { performed }
        require(performed && pet.onGround && pet.anim.name == "gaming")

        // The third form exposes exactly the same action submenu as the first.
        ground()
        let comparison = manager.spawn(name: "Menu test", hue: 0, species: "whitemon", needs: (70,70,70))
        comparison.onGround = true; comparison.idle()
        func actionTitles(_ p: Pet) -> [String] {
            manager.menu(for:p).items.first { $0.title == "Do Something" }!.submenu!.items.map(\.title)
        }
        require(actionTitles(pet) == actionTitles(comparison), "All previous action menu options are restored")
        for title in ["Jump","Sit Down","Lie Down","Climb a Wall","Fly to a Window"] {
            require(actionTitles(pet).contains(title), "Missing restored option: \(title)")
        }
        print("PASS: normal walking/running with flying art, throws, drops, impact fainting/recovery, climbing, rest, feeding, separate flight/landing and matching action menus")
    }
}
