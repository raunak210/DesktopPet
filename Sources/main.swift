import AppKit

// DesktopPet: a sprite-sheet desktop companion.
//
//   DesktopPet                       run the pet
//   DesktopPet --config path.json    use another pet.json (sheet path is relative to it)
//   DesktopPet --debug-sheet out.png write a contact sheet of every animation and exit
//   DesktopPet --render-test out.png render the pet in many states and exit
//   DesktopPet --prepare-cutout       remove the sheet's background with Apple's Vision
//                                    subject-lifting model and save the "cutout" PNG

let args = CommandLine.arguments

func argValue(_ flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}

func configURL() -> URL {
    if let p = argValue("--config") { return URL(fileURLWithPath: p) }
    if let r = Bundle.main.resourceURL?.appendingPathComponent("pet.json"), FileManager.default.fileExists(atPath: r.path) { return r }
    // Running the bare binary from the project folder.
    let exe = URL(fileURLWithPath: args[0]).deletingLastPathComponent()
    for c in [exe.appendingPathComponent("pet.json"), exe.appendingPathComponent("../Resources/pet.json"),
              URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/pet.json")]
    where FileManager.default.fileExists(atPath: c.path) { return c }
    return URL(fileURLWithPath: "pet.json")
}

func writePNG(_ img: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path)
    guard let d = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(d, img, nil)
    CGImageDestinationFinalize(d)
}

func makeContext(_ w: Int, _ h: Int) -> CGContext {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    return ctx
}

/// One row per animation, frames at their on-screen size, baseline and anchor marked.
func debugSheet(_ lib: SpriteLibrary, to path: String) {
    var names = lib.animations.keys.sorted()
    if let only = argValue("--only") { let want = Set(only.split(separator: ",").map(String.init)); names = names.filter { want.contains($0) } }
    let k = CGFloat(Settings.shared.size) * lib.sizeFactor / lib.baseHeight * CGFloat(Double(argValue("--zoom") ?? "1") ?? 1)
    let rowH = Int(lib.maxExtent * k + 34)
    let width = max(1900, 150 + Int(lib.maxExtent * k + 6) * (names.compactMap { lib.animations[$0]?.frames.count }.max() ?? 8))
    let ctx = makeContext(width, rowH * (names.count + 1))
    let bg = (argValue("--bg") ?? "0.86,0.93,0.97").split(separator: ",").compactMap { Double($0) }
    ctx.setFillColor(CGColor(red: bg.count == 3 ? bg[0] : 0.86, green: bg.count == 3 ? bg[1] : 0.93, blue: bg.count == 3 ? bg[2] : 0.97, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: rowH * (names.count + 1)))
    ctx.interpolationQuality = .high
    var y = CGFloat(rowH * names.count) + 10
    // Effects row on top.
    var x: CGFloat = 130
    ("effects" as NSString).draw(at: CGPoint(x: 6, y: y + 20), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
    for (n, f) in lib.effects.sorted(by: { $0.key < $1.key }) {
        let effectScale = 32 / CGFloat(max(f.width, f.height))
        let effectWidth = CGFloat(f.width) * effectScale
        ctx.draw(f.image, in: CGRect(x: x, y: y + 10, width: effectWidth, height: CGFloat(f.height) * effectScale))
        (n as NSString).draw(at: CGPoint(x: x, y: y - 2), withAttributes: [.font: NSFont.systemFont(ofSize: 9)])
        x += max(effectWidth, 62) + 10
    }
    for name in names {
        y -= CGFloat(rowH)
        let a = lib.animations[name]!
        ("\(name)\n\(a.frames.count)f \(Int(a.fps))fps \(a.faces)" as NSString).draw(at: CGPoint(x: 6, y: y + 16),
                                                                       withAttributes: [.font: NSFont.boldSystemFont(ofSize: 12)])
        x = 130
        ctx.setStrokeColor(CGColor(red: 0.9, green: 0.3, blue: 0.3, alpha: 0.5))
        ctx.stroke(CGRect(x: 130, y: y + 8, width: CGFloat(width - 140), height: 0.5))
        for f in a.frames {
            let kk = k * f.scale
            let w = CGFloat(f.width) * kk, h = CGFloat(f.height) * kk
            if x + w > CGFloat(width) { break }
            ctx.draw(f.image, in: CGRect(x: x, y: y + 8 - f.anchorY * kk, width: w, height: h))
            ctx.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
            ctx.stroke(CGRect(x: x + f.anchorX * kk, y: y + 8, width: 0.5, height: h))
            x += w + 6
        }
    }
    writePNG(ctx.makeImage()!, to: path)
}

/// `--measure`: width of her bow (the biggest solid-black blob in the top half) in every frame,
/// in sheet pixels, so sections drawn at different zoom levels can be given matching scales.
func measureBows(_ lib: SpriteLibrary) {
    for name in lib.animations.keys.sorted() {
        var widths: [String] = []
        for f in lib.animations[name]!.frames {
            let w = f.width, h = f.height
            var px = [UInt8](repeating: 0, count: w * h * 4)
            guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            ctx.draw(f.image, in: CGRect(x: 0, y: 0, width: w, height: h))
            // Row 0 of the buffer is the top of the image.
            var on = [Bool](repeating: false, count: w * h)
            for i in 0..<(w * h) {
                let a = px[i * 4 + 3]
                on[i] = a > 200 && max(px[i * 4], px[i * 4 + 1], px[i * 4 + 2]) < 45
            }
            // Erode twice so outlines and hair strands drop out and only filled shapes stay.
            for _ in 0..<2 {
                var nxt = on
                for y in 0..<h { for x in 0..<w where on[y * w + x] {
                    if x == 0 || y == 0 || x == w - 1 || y == h - 1 || !on[y * w + x - 1] || !on[y * w + x + 1] || !on[(y - 1) * w + x] || !on[(y + 1) * w + x] { nxt[y * w + x] = false }
                } }
                on = nxt
            }
            var seen = [Bool](repeating: false, count: w * h)
            var best = (area: 0, minX: 0, maxX: 0, minY: 0)
            for start in 0..<(w * h) where on[start] && !seen[start] && start / w < h * 6 / 10 {
                var stack = [start]; seen[start] = true
                var area = 0, mnx = w, mxx = 0, mny = h
                while let q = stack.popLast() {
                    area += 1
                    let x = q % w, y = q / w
                    mnx = min(mnx, x); mxx = max(mxx, x); mny = min(mny, y)
                    for n in [q - 1, q + 1, q - w, q + w] where n >= 0 && n < w * h && on[n] && !seen[n] && abs(n % w - x) <= 1 {
                        seen[n] = true; stack.append(n)
                    }
                }
                if area > best.area { best = (area, mnx, mxx, mny) }
            }
            widths.append(best.area > 15 ? "\(best.maxX - best.minX + 5)" : "-")
        }
        print(name.padding(toLength: 11, withPad: " ", startingAt: 0), widths.joined(separator: " "))
    }
}

/// Renders a grid of pet states through the real renderer, for checking without a screen.
func renderTest(_ lib: SpriteLibrary, to path: String) {
    let pet = Pet(name: lib.name, lib: lib, at: CGPoint(x: 500, y: 300))
    let cw = Int(pet.canvasSize.width), ch = Int(pet.canvasSize.height)
    typealias Scene = (String, (Pet) -> Void)
    let scenes: [Scene] = [
        ("idle", { $0.idle() }),
        ("walk →", { $0.wander(); $0.facingRight = true; $0.play("walk") }),
        ("run ←", { $0.wander(run: true); $0.facingRight = false; $0.play("run") }),
        ("look at cursor →", { $0.idle(); $0.facingRight = true; $0.play("lookSide") }),
        ("jump", { $0.setState(.air); $0.play("jumpUp"); $0.squash = 1.12 }),
        (lib.flightOnly ? "ascending flight →" : "climb right wall", { p in p.setState(p.flightOnly ? .fly : .climb); p.facingRight = true; p.rotation = p.flightOnly ? 0 : .pi / 2; p.play("climb") }),
        (lib.flightOnly ? "ascending flight ←" : "climb left wall", { p in p.setState(p.flightOnly ? .fly : .climb); p.facingRight = false; p.rotation = p.flightOnly ? 0 : -.pi / 2; p.play("climb") }),
        ("dragged + swing", { p in p.setState(.dragged); p.play("drag"); p.pivot = CGPoint(x: 0, y: 95); p.rotation = 0.45 }),
        ("petting", { p in p.doEmote("love", line: "Hehe~"); for _ in 0..<4 { p.spawnEffect("heart") } }),
        ("sleep", { p in p.setState(.sleep); p.play("sleep"); p.spawnEffect("zz"); p.say("Zzz…") }),
        ("knocked out", { p in p.knockOut(); p.koPhase = 1; p.play("ko"); p.spawnEffect("swirl"); p.spawnEffect("starSmall") }),
        ("annoyed", { p in p.doEmote("annoyed", line: "Stop poking me!"); p.spawnEffect("anger") }),
        ("dance", { p in p.doEmote("dance"); p.spawnEffect("note"); p.spawnEffect("note") }),
        ("eating", { p in p.setState(.eat); p.play("eat"); p.spawnEffect("heartSmall") }),
        ("peek (left edge)", { p in p.setState(.peek); p.play("peek"); p.forceFlip = false }),
        ("click", { p in p.doEmote("click"); p.spawnEffect("sparkleSmall"); p.spawnEffect("sparkle") }),
        ("tickled", { p in p.doEmote("laugh", line: "Hahaha! That tickles!") }),
        (lib.flightOnly ? "air brake" : "landing dust", { p in p.setState(.landing); p.play("land"); p.squash = 0.8; if !p.flightOnly { p.spawnDust() } }),
        ("flying ←", { p in p.setState(.fly); p.facingRight = false; p.play("fly"); p.offset.y = 4; p.rotation = -0.08
                         p.pivot = CGPoint(x: 0, y: p.spriteHeight / 2); for _ in 0..<4 { p.spawnEffect("sparkleSmall") } }),
        ("flying →", { p in p.setState(.fly); p.facingRight = true; p.play("fly"); p.animTime = 0.4 }),
        ("hover by cursor", { p in p.setState(.fly); p.facingRight = true; p.play("hover"); p.say("Here I am!") }),
        ("gaming", { p in p.startActivity(Activity.all[0], duration: 5) }),
        ("reading", { p in p.startActivity(Activity.all[1], duration: 5) }),
        ("laptop", { p in p.startActivity(Activity.all[2], duration: 5) }),
        ("ramen", { p in p.startActivity(Activity.all[4], duration: 5) }),
        ("bubble tea", { p in p.startActivity(Activity.all[5], duration: 5) }),
        ("singing", { p in p.startActivity(Activity.all[7], duration: 5); p.spawnEffect("note") }),
        ("bunny", { p in p.startActivity(Activity.all[8], duration: 5) }),
        ("wave", { p in p.doEmote("wave", line: "Hi hi!") }),
        ("thinking", { p in p.doEmote("think") }),
    ]
    let cols = 6
    let rows = (scenes.count + cols - 1) / cols
    let ctx = makeContext(cw * cols, ch * rows)
    ctx.setFillColor(CGColor(red: 0.78, green: 0.86, blue: 0.92, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: cw * cols, height: ch * rows))
    for (i, (label, setup)) in scenes.enumerated() {
        pet.particles.removeAll()
        pet.bubble = nil
        pet.offset = .zero
        pet.rotation = 0
        pet.pivot = .zero
        pet.squash = 1
        pet.forceFlip = nil
        setup(pet)
        // Advance 0.3 s so particles and the speech bubble have faded in.
        pet.animTime += 0.3
        pet.particles = pet.particles.map { var q = $0; q.life -= 0.25; q.pos.x += q.vel.dx * 0.25; q.pos.y += q.vel.dy * 0.25; return q }
        if var b = pet.bubble { b.life -= 0.3; pet.bubble = b }
        let ox = CGFloat((i % cols) * cw), oy = CGFloat((rows - 1 - i / cols) * ch)
        ctx.saveGState()
        ctx.translateBy(x: ox, y: oy)
        ctx.setStrokeColor(CGColor(red: 0.4, green: 0.5, blue: 0.6, alpha: 0.5))
        ctx.stroke(CGRect(x: 0, y: 0, width: cw, height: ch))
        ctx.setStrokeColor(CGColor(red: 0.3, green: 0.6, blue: 0.3, alpha: 0.6))
        ctx.stroke(CGRect(x: 0, y: pet.footLocal.y, width: CGFloat(cw), height: 0.5))
        PetRenderer.draw(pet, in: ctx)
        (label as NSString).draw(at: CGPoint(x: 6, y: 6), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
        ctx.restoreGState()
    }
    writePNG(ctx.makeImage()!, to: path)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let lib = try SpriteLibrary.load(configURL: configURL())
            PetManager.shared.start(lib: lib, whitemon: try companion("whitemon.json"), whitemon2: try companion("whitemon2.json"),
                                    whitemon3: try companion("whitemon3.json"), blonde: try companion("blonde.json"))
            if args.contains("--selftest") { SelfTest.run() }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let a = NSAlert()
            a.messageText = "Desktop Pet couldn't start"
            a.informativeText = error.localizedDescription
            a.runModal()
            NSApp.terminate(nil)
        }
    }

    private func companion(_ file: String) throws -> SpriteLibrary {
        let candidates = [configURL().deletingLastPathComponent().appendingPathComponent(file),
                          Bundle.main.resourceURL?.appendingPathComponent(file),
                          URL(fileURLWithPath: "Resources/\(file)")].compactMap { $0 }
        guard let url = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            throw SpriteError.message("Character artwork is missing. Rebuild DesktopPet with Resources/\(file).")
        }
        return try SpriteLibrary.load(configURL: url)
    }

    func applicationWillTerminate(_ notification: Notification) { PetManager.shared.save() }
}

let app = NSApplication.shared

if let sheet = argValue("--analyze"), args.count > (args.firstIndex(of: "--analyze") ?? 0) + 2 {
    // Map a new sheet: shows the keyed sprites, caption labels (yellow) and blobs (numbered).
    let out = args[args.firstIndex(of: "--analyze")! + 2]
    let tol = Double(argValue("--tolerance") ?? "") ?? 40
    guard let s = SheetSlicer(url: URL(fileURLWithPath: sheet), tolerance: tol) else { print("Can't read \(sheet)"); exit(1) }
    s.writeDebug(to: URL(fileURLWithPath: out), regions: s.labelRects.map { ("", $0) })
    print("Wrote \(out): \(s.labelRects.count) labels, \(s.items.count) blobs")
    for (i, it) in s.items.enumerated() where it.isMajor || args.contains("--all") {
        print(i, Int(it.rect.minX), Int(it.rect.minY), Int(it.rect.maxX), Int(it.rect.maxY))
    }
    exit(0)
}

if args.contains("--prepare-cutout") {
    do {
        let cfgURL = configURL()
        let cfg = try JSONDecoder().decode(PetConfig.self, from: Data(contentsOf: cfgURL))
        let dir = cfgURL.deletingLastPathComponent()
        let out = dir.appendingPathComponent(cfg.cutout ?? "spritesheet-cutout.png")
        print("Removing the background with Vision…")
        let n = try Matting.prepare(config: cfg, sheetURL: dir.appendingPathComponent(cfg.sheet), outURL: out) { print($0) }
        print("Wrote \(out.path) (\(n) regions)")
        exit(0)
    } catch {
        FileHandle.standardError.write("Error: \(error.localizedDescription)\n".data(using: .utf8)!)
        exit(1)
    }
}

if args.contains("--measure") {
    do { measureBows(try SpriteLibrary.load(configURL: configURL())) } catch { print(error) }
    exit(0)
}
if let out = argValue("--debug-sheet") ?? argValue("--render-test") {
    do {
        let lib = try SpriteLibrary.load(configURL: configURL())
        if args.contains("--debug-sheet") { debugSheet(lib, to: out) } else { renderTest(lib, to: out) }
        print("Wrote \(out)")
        exit(0)
    } catch {
        FileHandle.standardError.write("Error: \(error.localizedDescription)\n".data(using: .utf8)!)
        exit(1)
    }
}

let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
