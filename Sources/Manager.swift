import AppKit
import Carbon

/// Owns every pet and toy, drives the frame loop, and builds the menus.
final class PetManager: NSObject, NSMenuDelegate {
    static let shared = PetManager()

    private(set) var baseLib: SpriteLibrary!
    /// Every other species by id; "mochi" uses `baseLib`.
    private var companions: [String: SpriteLibrary] = [:]
    private(set) var pets: [Pet] = []
    let toys = ToyManager()
    private var timer: Timer?
    private var last = now
    private(set) var hidden = false
    private var statusItem: NSStatusItem?
    private var lastSave = now
    private var lastAFKCheck = now
    private var awaySince: TimeInterval?
    private var appliedSize = Settings.shared.size
    private var observers: [NSObjectProtocol] = []
    private let defaults: UserDefaults
    private let presentsWindows: Bool

    /// Tests use memory-only defaults and keep windows hidden; normal launches use macOS defaults.
    init(defaults: UserDefaults = .standard, presentsWindows: Bool = true) {
        self.defaults = defaults
        self.presentsWindows = presentsWindows
        super.init()
    }

    /// One pet in three stages, so summoning finds it whichever it is in.
    static let whitemonStages = PetCharacter.whitemon.species

    func start(lib: SpriteLibrary, whitemon: SpriteLibrary, whitemon2: SpriteLibrary, whitemon3: SpriteLibrary, blonde: SpriteLibrary) {
        baseLib = lib
        companions = ["whitemon": whitemon, "whitemon2": whitemon2, "whitemon3": whitemon3, "blonde": blonde]
        World.shared.refresh(force: true)
        loadPets()
        guard presentsWindows else { return }
        setupStatusItem()
        setupHotKeys()
        setupObservers()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: Pets

    func library(for species: String) -> SpriteLibrary? { species == "mochi" ? baseLib : companions[species] }

    @discardableResult
    func spawn(name: String, hue: Double, species: String = "mochi", id: UUID = UUID(), needs: (Double, Double, Double)? = nil, at p: CGPoint? = nil) -> Pet {
        let source = library(for: species) ?? baseLib!
        let lib = hue == 0 ? source : source.tinted(hue: CGFloat(hue))
        let vf = NSScreen.main?.visibleFrame ?? World.shared.visibleFrames.first ?? CGRect(x: 0, y: 0, width: 1200, height: 800)
        let start = p ?? CGPoint(x: CGFloat(rnd(Double(vf.minX + 150)...Double(max(vf.minX + 151, vf.maxX - 150)))),
                                 y: vf.maxY - CGFloat(Settings.shared.size) * lib.sizeFactor * 1.2)
        let pet = Pet(id: id, name: name, species: species, lib: lib, at: start)
        pet.manager = self
        if let n = needs { (pet.hunger, pet.energy, pet.happiness) = n }
        else if let n = source.startingNeeds { (pet.hunger, pet.energy, pet.happiness) = (n.hunger, n.energy, n.happiness) }
        pets.append(pet)
        pet.respawnAt(start)
        if !hidden && presentsWindows { pet.window.orderFrontRegardless() }
        return pet
    }

    private func currentPet(for character: PetCharacter) -> Pet? {
        pets.first { character.species.contains($0.species) }
    }

    /// Recall by species, so renames, old tinted friends and evolution never create duplicates.
    /// Existing characters can still be called when all six legacy pet slots are occupied.
    func summon(_ character: PetCharacter) {
        if let pet = currentPet(for: character) {
            if hidden { toggleHidden() }
            if presentsWindows { pet.window.orderFrontRegardless() }
            if pet.state == .sleep { pet.wakeUp(line: character == .whitemon ? "Toge, toge! ♥" : "I'm here! ♥") }
            pet.comeHere()
            return
        }
        guard pets.count < 6, let library = library(for: character.rawValue) else { return }
        if hidden { toggleHidden() }
        let pet = spawn(name: library.name, hue: 0, species: character.rawValue)
        pet.say(character == .whitemon ? "Toge, toge! Let's play! ♥" : "Hi! I'm \(pet.name)! ♥")
        pet.spawnBurst("sparkle", count: 8)
        save()
    }

    func summonWhitemon() { summon(.whitemon) }

    func remove(_ pet: Pet) {
        guard pets.count > 1 else { return }
        pet.window.orderOut(nil)
        pets.removeAll { $0 === pet }
        save()
    }

    func toggleHidden() {
        hidden.toggle()
        for p in pets { hidden || !presentsWindows ? p.window.orderOut(nil) : p.window.orderFrontRegardless() }
        toys.setVisible(!hidden)
    }

    // MARK: Frame loop

    private func tick() {
        let t = now
        let dt = min(0.05, t - last)
        last = t
        guard !hidden else { return }
        World.shared.refresh()
        if Settings.shared.size != appliedSize {
            appliedSize = Settings.shared.size
            pets.forEach { $0.layoutChanged() }
        }
        toys.update(dt: dt)
        let mouse = NSEvent.mouseLocation
        for p in pets {
            p.update(dt: dt)
            p.syncWindow()
            let interactive = p.pressing || p.dragging || p.hitTest(global: mouse)
            if p.window.ignoresMouseEvents == interactive { p.window.ignoresMouseEvents = !interactive }
            let sig = PetRenderer.signature(p)
            if !p.particles.isEmpty || sig != p.view.lastSignature {
                p.view.lastSignature = sig
                p.view.needsDisplay = true
            }
        }
        friendsMeet()
        if t - lastAFKCheck > 5 { lastAFKCheck = t; checkUserPresence() }
        if t - lastSave > 30 { save() }
    }

    private func friendsMeet() {
        guard pets.count > 1 else { return }
        for i in 0..<pets.count {
            for j in (i + 1)..<pets.count {
                let a = pets[i], b = pets[j]
                let greetingHeight: CGFloat = a.flightOnly || b.flightOnly ? min(a.displaySize, b.displaySize) * 0.4 : 6
                guard a.onGround || a.flightOnly, b.onGround || b.flightOnly, abs(a.pos.y - b.pos.y) < greetingHeight,
                      abs(a.pos.x - b.pos.x) < 60 * a.sizeFactor,
                      ([.idle, .walk].contains(a.state) || a.flightOnly && a.state == .fly),
                      ([.idle, .walk].contains(b.state) || b.flightOnly && b.state == .fly) else { continue }
                if a.ready("friend", 40) && b.ready("friend", 40) {
                    a.greet(b)
                    b.greet(a)
                }
            }
        }
    }

    /// Pets doze off while you're away and greet you when you come back.
    private func checkUserPresence() {
        let idle = userIdleSeconds()
        if idle > 600 {
            if awaySince == nil { awaySince = now }
            for p in pets where p.isCalm && p.state != .sleep && chance(0.2) { p.goToSleep() }
        } else if idle < 3, awaySince != nil {
            awaySince = nil
            for p in pets {
                if p.state == .sleep { p.wakeUp(line: Lines.welcomeBack.randomElement()) }
                else if p.isCalm { p.doEmote("happy", line: Lines.welcomeBack.randomElement()) }
            }
        }
    }

    // MARK: Persistence

    func save() {
        lastSave = now
        let saved = pets.map {
            SavedPet(id: $0.id.uuidString, name: $0.name, hue: Double($0.lib.hue), hunger: $0.hunger, energy: $0.energy, happiness: $0.happiness, species: $0.species)
        }
        if let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: "pets")
            defaults.set(Date(), forKey: "savedAt")
        }
    }

    private func loadPets() {
        var saved: [SavedPet] = []
        if let data = defaults.data(forKey: "pets"), let s = try? JSONDecoder().decode([SavedPet].self, from: data) {
            saved = s
        }
        let away = min(12 * 3600, Date().timeIntervalSince(defaults.object(forKey: "savedAt") as? Date ?? Date()))
        if saved.isEmpty {
            let p = spawn(name: baseLib.name, hue: 0)
            p.say("Hi! I'm \(baseLib.name)! " + Lines.greeting())
            return
        }
        for s in saved {
            // Time passes while the app is closed: a bit hungrier, well rested.
            // An evolved pet comes back with at least a little to spare, so closing the app never costs it its stage.
            let spare = library(for: s.speciesID)?.devolution.map { $0.at + 10 } ?? 0
            let needs = (max(5, spare, s.hunger - away * 0.004), max(spare, min(100, s.energy + away * 0.05)),
                         max(10, spare, s.happiness - away * 0.002))
            let p = spawn(name: s.displayName, hue: s.hue, species: s.speciesID, id: UUID(uuidString: s.id) ?? UUID(), needs: needs)
            if p === pets.first { p.say(Lines.greeting()) }
        }
    }

    // MARK: Menus

    func menu(for pet: Pet?) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        build(m, pet: pet)
        return m
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        build(menu, pet: nil)
    }

    private func bar(_ v: Double) -> String {
        let n = Int((v / 100 * 8).rounded())
        return String(repeating: "▰", count: n) + String(repeating: "▱", count: 8 - n) + "  \(Int(v))%"
    }

    private func mood(_ p: Pet) -> String {
        if p.state == .sleep { return "Sleeping 💤" }
        if p.hunger < 25 { return "Hungry 🍙" }
        if p.energy < 20 { return "Sleepy 🥱" }
        switch p.happiness {
        case 75...: return "Very happy 😊"
        case 50...: return "Happy 🙂"
        case 25...: return "Okay 😐"
        default: return "Sad 😢"
        }
    }

    private func petSection(_ m: NSMenu, _ pet: Pet) {
        m.header("🐾 \(pet.name) — \(mood(pet))")
        m.header("Hunger      \(bar(pet.hunger))")
        m.header("Energy       \(bar(pet.energy))")
        m.header("Happiness  \(bar(pet.happiness))")
        if let progress = pet.evolutionProgress, let e = pet.lib.evolution {
            m.header("Evolution   \(bar(progress))")
            m.header("✨ Evolves when all three reach \(Int(e.at))%")
        }
        if let d = pet.lib.devolution, let first = library(for: d.into) {
            m.header("⚠️ Back to \(first.name) if any drops to \(Int(d.at))%")
        }
        m.addItem(.separator())
        m.add("Pet \(pet.name) ♥") { pet.petted(); pet.spawnBurst("heart", count: 3) }
        m.submenu("Feed") { sub in
            for f in ToyManager.foods { sub.add(f) { self.toys.spawnFood(f, near: pet.pos) } }
        }
        if toys.ball != nil { m.add("Put Ball Away") { if let b = self.toys.ball { self.toys.remove(b) } } }
        else { m.add("Play Ball ⚽️") { self.toys.spawnBall(near: pet.pos) } }
        m.add("Come Here") { pet.comeHere() }
        if pet.canFly {
            if pet.isFlying { m.add(pet.flightOnly ? "Hover Here 🪽" : "Land Now 🪶") { pet.landSoon() } }
            else { m.add("Fly Around ✨") { pet.startFlying(.roam) } }
        }
        m.submenu("Do Something") { sub in
            let g = pet.whenGrounded
            sub.add(pet.flightOnly ? "Boost Upward" : "Jump") { g { pet.jump() } }
            if pet.flightOnly { sub.add("Air Dash") { pet.wander(run: true) } }
            sub.add("Dance") { g { pet.dance() } }
            sub.add("Wave") { g { pet.doEmote("wave", line: "Hi hi!") } }
            sub.add(pet.flightOnly ? "Rest in the Air" : "Sit Down") { g { pet.sitDown() } }
            sub.add(pet.flightOnly ? "Relaxed Hover" : "Lie Down") { g { pet.lounge() } }
            if pet.state == .sleep { sub.add("Wake Up") { pet.wakeUp() } } else { sub.add("Take a Nap") { pet.goToSleep() } }
            if !pet.flightOnly { sub.add("Climb a Wall") { g { pet.climbNearestWall() } } }
            sub.add("Peekaboo") { g { pet.peekNearestEdge() } }
            if pet.canFly {
                sub.add("Fly to Me") { pet.isFlying ? pet.comeHere() : pet.startFlying(.cursor, line: Lines.comeHere.randomElement()) }
                if !pet.flightOnly { sub.add("Fly to a Window") { pet.isFlying ? pet.landSoon() : pet.startFlying(.land, line: "") } }
            }
            sub.addItem(.separator())
            sub.add("Think") { g { pet.doEmote("think") } }
            sub.add("Flex") { g { pet.doEmote("flex") } }
            sub.add("Thumbs Up") { g { pet.doEmote("thumbsUp") } }
            sub.add("Big Hug") { g { pet.doEmote("hug") } }
            sub.add("Laugh") { g { pet.doEmote("laugh") } }
            sub.add("Wink") { g { pet.doEmote("wink") } }
            sub.add("Say Something") { pet.chatter() }
        }
        if !pet.activities.isEmpty {
            m.submenu("Activities") { sub in
                for a in pet.activities { sub.add(a.title) { pet.whenGrounded { pet.startActivity(a) } } }
                sub.addItem(.separator())
                sub.add("Surprise Me") { pet.whenGrounded { pet.startActivity() } }
            }
        }
        m.add("Rename \(pet.name)…") { self.rename(pet) }
        if pets.count > 1 { m.add("Say Goodbye to \(pet.name)") { self.remove(pet) } }
    }

    private func build(_ m: NSMenu, pet: Pet?) {
        m.autoenablesItems = false
        if let pet {
            petSection(m, pet)
        } else {
            for p in pets {
                m.submenu("🐾 \(p.name) — \(mood(p))") { self.petSection($0, p) }
            }
            if !pets.isEmpty {
                m.addItem(.separator())
                m.add("Feed Everyone 🍙", key: "f", modifiers: [.control, .option]) {
                    for p in self.pets { self.toys.spawnFood(near: p.pos) }
                }
                m.add(toys.ball == nil ? "Play Ball ⚽️" : "Put Ball Away", key: "b", modifiers: [.control, .option]) { self.toggleBall() }
                m.add("Come Here", key: "c", modifiers: [.control, .option]) { self.pets.forEach { $0.comeHere() } }
            }
        }
        m.addItem(.separator())
        m.add("Follow the Cursor", on: Settings.shared.followCursor) {
            Settings.shared.followCursor.toggle()
            if Settings.shared.followCursor { self.pets.forEach { if $0.isCalm { $0.decide() } } }
        }
        m.add(Settings.shared.sounds ? "Sound 🔊" : "Sound 🔇", key: "s", modifiers: [.control, .option],
              on: Settings.shared.sounds) { self.toggleSound() }
        for character in PetCharacter.allCases {
            let current = currentPet(for: character)
            let title = character == .whitemon ? current?.lib.name ?? character.title : character.title
            let icon = character == .whitemon && current?.species == "whitemon3" ? "🕊️" : character.icon
            m.add("\(current == nil ? "Summon" : "Call") \(title)\(current == nil ? "" : " Here") \(icon)",
                  key: character == .whitemon ? "t" : "", modifiers: [.control, .option],
                  enabled: current != nil || pets.count < 6) { self.summon(character) }
        }
        if pets.count >= 6 { m.header("Say goodbye to a pet to summon a new character") }
        m.submenu("Settings") { s in
            s.submenu("Size") { sz in
                for (label, v) in [("Small", 75.0), ("Medium", 110.0), ("Large", 150.0), ("Huge", 200.0)] {
                    sz.add(label, on: abs(Settings.shared.size - v) < 1) { Settings.shared.size = v }
                }
                sz.addItem(.separator())
                sz.header("Tip: ⌥-scroll on a pet to resize")
            }
            s.submenu("Speed") { sp in
                for (label, v) in [("Slow", 0.6), ("Normal", 1.0), ("Fast", 1.5), ("Zoomies", 2.2)] {
                    sp.add(label, on: abs(Settings.shared.speed - v) < 0.01) { Settings.shared.speed = v }
                }
            }
            s.addItem(.separator())
            s.add("Walk on Windows", on: Settings.shared.walkOnWindows) { Settings.shared.walkOnWindows.toggle() }
            s.add("Climb Walls", on: Settings.shared.climbWalls) { Settings.shared.climbWalls.toggle() }
            s.add("Can Fly ✨", on: Settings.shared.canFly) {
                Settings.shared.canFly.toggle()
                if !Settings.shared.canFly { self.pets.filter { !$0.flightOnly }.forEach { $0.landSoon() } }
            }
            s.add("React to Cursor", on: Settings.shared.reactToCursor) { Settings.shared.reactToCursor.toggle() }
            s.add("Comment on Apps", on: Settings.shared.appComments) { Settings.shared.appComments.toggle() }
            s.add("Speech Bubbles", on: Settings.shared.bubbles) { Settings.shared.bubbles.toggle() }
            s.add("Preview Voice", enabled: Settings.shared.sounds) { Sfx.preview() }
            s.add("Always on Top", on: Settings.shared.alwaysOnTop) { Settings.shared.alwaysOnTop.toggle() }
            s.addItem(.separator())
            s.add("Launch at Login", on: LoginItem.isEnabled) { LoginItem.toggle() }
        }
        m.add(hidden ? "Show Pets" : "Hide Pets", key: "p", modifiers: [.control, .option]) { self.toggleHidden() }
        m.addItem(.separator())
        m.add("Quit Desktop Pet", key: "q") { self.save(); NSApp.terminate(nil) }
    }

    /// Turns every voice reaction on or off. Off also cuts a line that is playing.
    /// She confirms with a bubble, and with her voice when sound comes back on.
    private func toggleSound() {
        Settings.shared.sounds.toggle()
        let on = Settings.shared.sounds
        if !hidden, let p = pets.first(where: { $0.state != .sleep }) ?? pets.first {
            p.say(on ? "Sound on! ♪" : "Shh… sound off.", duration: 1.6)
        }
        if on { Sfx.preview() }
    }

    private func toggleBall() {
        if let b = toys.ball { toys.remove(b) } else if let p = pets.randomElement() { toys.spawnBall(near: p.pos) }
    }

    private func rename(_ pet: Pet) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Rename \(pet.name)"
        alert.informativeText = "What should your pet be called?"
        let field = NSTextField(frame: CGRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = pet.name
        alert.accessoryView = field
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            let n = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !n.isEmpty {
                pet.name = String(n.prefix(24))
                pet.doEmote("happy", line: "I'm \(pet.name) now!")
                save()
            }
        }
    }

    // MARK: Status item, hotkeys, system events

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let f = baseLib.animations["idle"]?.frames.first {
            let h: CGFloat = 19
            let w = h * CGFloat(f.width) / CGFloat(f.height)
            let img = NSImage(size: NSSize(width: w, height: h), flipped: false) { rect in
                NSGraphicsContext.current?.cgContext.draw(f.image, in: rect)
                return true
            }
            item.button?.image = img
        } else {
            item.button?.title = "🐾"
        }
        item.button?.toolTip = Settings.shared.sounds ? "Desktop Pet" : "Desktop Pet (sound off)"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    private func setupHotKeys() {
        let mods = controlKey | optionKey
        HotKeys.shared.register(keyCode: kVK_ANSI_P, modifiers: mods) { [weak self] in self?.toggleHidden() }
        HotKeys.shared.register(keyCode: kVK_ANSI_F, modifiers: mods) { [weak self] in
            guard let self, !self.hidden else { return }
            for p in self.pets { self.toys.spawnFood(near: p.pos) }
        }
        HotKeys.shared.register(keyCode: kVK_ANSI_B, modifiers: mods) { [weak self] in
            guard let self, !self.hidden else { return }
            self.toggleBall()
        }
        HotKeys.shared.register(keyCode: kVK_ANSI_C, modifiers: mods) { [weak self] in self?.pets.forEach { $0.comeHere() } }
        HotKeys.shared.register(keyCode: kVK_ANSI_S, modifiers: mods) { [weak self] in self?.toggleSound() }
        HotKeys.shared.register(keyCode: kVK_ANSI_T, modifiers: mods) { [weak self] in self?.summonWhitemon() }
    }

    private func setupObservers() {
        let ws = NSWorkspace.shared.notificationCenter
        observers.append(ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, Settings.shared.appComments, !self.hidden,
                  let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
                  let name = app.localizedName, chance(0.12),
                  let p = self.pets.filter({ $0.isCalm && $0.state != .sleep }).randomElement(),
                  p.ready("appComment", 180) else { return }
            let lines = ["Ooh, \(name)!", "Working in \(name)?", "\(name) again? Hehe.", "Good luck in \(name)!", "What's in \(name)?"]
            p.doEmote(chance(0.5) ? "chatty" : "notice", line: lines.randomElement())
        })
        observers.append(ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            World.shared.refresh(force: true)
            for p in self?.pets ?? [] {
                if p.state == .sleep { p.wakeUp(line: Lines.welcomeBack.randomElement()) }
                else if p.isCalm { p.doEmote("happy", line: Lines.welcomeBack.randomElement()) }
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            World.shared.refresh(force: true)
            for p in self?.pets ?? [] where !World.shared.isOpen(CGPoint(x: p.pos.x, y: p.pos.y + 5)) { p.respawn() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .petSettingsChanged, object: nil, queue: .main) { [weak self] _ in
            self?.statusItem?.button?.toolTip = Settings.shared.sounds ? "Desktop Pet" : "Desktop Pet (sound off)"
            let level: NSWindow.Level = Settings.shared.alwaysOnTop ? .floating : .normal
            for p in self?.pets ?? [] where p.window.level != level { p.window.level = level }
            for t in self?.toys.toys ?? [] where t.window.level != level { t.window.level = level }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.save()
        })
    }
}
