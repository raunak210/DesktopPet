import AppKit
import ImageIO

// Offline regressions: no windows, timers, or changes to the user's saved pet.
var failures = 0
func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { failures += 1; print("FAIL: \(message)") }
}

struct Fixture {
    let width: Int, height: Int
    var pixels: [UInt8]

    init(_ width: Int, _ height: Int, _ background: [UInt8]) {
        self.width = width; self.height = height
        pixels = Array(repeating: background, count: width * height).flatMap { $0 }
    }

    mutating func fill(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ rgba: [UInt8]) {
        for y in y0..<y1 { for x in x0..<x1 {
            for c in 0..<4 { pixels[(y * width + x) * 4 + c] = rgba[c] }
        } }
    }

    func save(_ name: String) throws -> URL {
        let url = URL(fileURLWithPath: "build/validation/\(name).png")
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let img = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                          bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                          provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, img, nil)
        check(CGImageDestinationFinalize(dest), "fixture PNG written")
        return url
    }
}

try FileManager.default.createDirectory(atPath: "build/validation", withIntermediateDirectories: true)
let background: [UInt8] = [140, 100, 250, 255]
let ink: [UInt8] = [20, 16, 28, 255]
let hair: [UInt8] = [245, 230, 240, 255]
var matte = Fixture(256, 128, background)
matte.fill(24, 30, 78, 106, ink)
matte.fill(27, 33, 75, 103, hair)
matte.fill(35, 40, 68, 80, [152, 108, 238, 255]) // enclosed lavender shading
matte.fill(100, 40, 144, 84, ink)
matte.fill(104, 44, 140, 80, background) // actual enclosed background gap
matte.fill(170, 20, 225, 105, ink)
matte.fill(173, 23, 222, 102, [180, 130, 220, 255]) // shade near an outline gap
matte.fill(170, 55, 175, 61, background)
let matteURL = try matte.save("matte-fixture")
let keyed = SheetSlicer(url: matteURL, tolerance: 40)!
check(keyed.alpha[50 * 256 + 50] == 255, "enclosed hair shading stays opaque")
check(keyed.alpha[58 * 256 + 180] == 255, "background flood stops at shaded hair")
check(keyed.alpha[60 * 256 + 120] == 0, "true enclosed background is removed")
check(keyed.alpha[10 * 256 + 5] == 0, "outside background is removed")
check(keyed.alpha[70 * 256 + 25] > 240, "dark character outlines survive")
check(SheetSlicer(url: matteURL, tolerance: 0) != nil, "zero tolerance is safe")

var caption = Fixture(160, 100, background)
caption.fill(10, 8, 115, 20, [24, 4, 100, 255])
caption.fill(40, 25, 84, 85, ink)
caption.fill(43, 28, 81, 82, hair)
let labelled = SheetSlicer(url: try caption.save("caption-fixture"), tolerance: 40)!
check(labelled.labelRects.count == 1, "caption detected")
check(labelled.alpha[14 * 160 + 50] == 0, "caption erased")
check(labelled.alpha[25 * 160 + 50] > 240, "caption margin does not cut the head below it (alpha \(labelled.alpha[25 * 160 + 50]), labels \(labelled.labelRects))")

var transparent = Fixture(80, 80, [0, 0, 0, 0])
transparent.fill(20, 20, 60, 60, [64, 64, 64, 64])
transparent.fill(39, 19, 40, 20, [24, 24, 24, 24])
let authored = SheetSlicer(url: try transparent.save("alpha-fixture"))!
check(authored.hadAlpha, "authored alpha detected")
check(authored.alpha[40 * 80 + 40] == 64, "authored soft alpha preserved")
check(authored.alpha[19 * 80 + 39] == 24, "fine translucent detail preserved")

// The same drawing at two positions in a sheet must render at the same origin.
// The second crop represents an atlas-edge frame that cannot be shifted further.
var registration = Fixture(160, 80, [0, 0, 0, 0])
registration.fill(20, 20, 40, 60, ink)
registration.fill(120, 20, 140, 60, ink)
let registrationImage = try registration.save("registration-fixture")
let registrationURL = URL(fileURLWithPath: "build/validation/registration.json")
var registrationConfig: [String: Any] = [
    "sheet": registrationImage.lastPathComponent,
    "sections": ["aligned": ["frames": [[0,0,80,80], [80,0,160,80]], "trim": false,
                             "anchorX": 30, "anchorXs": [30,50]]],
    "animations": ["idle": ["frames": ["aligned:0-1"]]],
]
try JSONSerialization.data(withJSONObject: registrationConfig).write(to: registrationURL)
let registered = try SpriteLibrary.load(configURL: registrationURL).anim("idle").frames
let normalSize = try SpriteLibrary.load(configURL: registrationURL)
check(normalSize.sizeFactor == 1, "legacy configs default to normal size")
registrationConfig["sizeFactor"] = 2.0
try JSONSerialization.data(withJSONObject: registrationConfig).write(to: registrationURL)
let doubled = try SpriteLibrary.load(configURL: registrationURL)
check(doubled.sizeFactor == 2 && doubled.tinted(hue: 0.4).sizeFactor == 2, "size factor survives loading and tinting")
for invalid in [0.0, -1.0] {
    registrationConfig["sizeFactor"] = invalid
    try JSONSerialization.data(withJSONObject: registrationConfig).write(to: registrationURL)
    do {
        _ = try SpriteLibrary.load(configURL: registrationURL)
        check(false, "invalid size factor must fail safely")
    } catch {
        check(error.localizedDescription.contains("sizeFactor"), "size validation reports the problem")
    }
}
registrationConfig.removeValue(forKey: "sizeFactor")
for y in 0..<80 { for worldX in -50..<50 {
    let masks = registered.map { frame -> UInt8 in
        let x = worldX + Int(frame.anchorX)
        return x >= 0 && x < frame.width ? frame.mask[y * frame.width + x] : 0
    }
    check(masks[0] == masks[1], "per-frame registration prevents a sheet-edge loop jump")
} }
registrationConfig["sections"] = ["aligned": ["frames": [[0,0,80,80], [80,0,160,80]],
                                               "trim": false, "anchorXs": [30]]]
try JSONSerialization.data(withJSONObject: registrationConfig).write(to: registrationURL)
do {
    _ = try SpriteLibrary.load(configURL: registrationURL)
    check(false, "incomplete horizontal anchors must fail safely")
} catch {
    check(error.localizedDescription.contains("horizontal anchor"), "horizontal anchor validation reports the problem")
}

let configURL = URL(fileURLWithPath: "Resources/pet.json")
let config = try JSONDecoder().decode(PetConfig.self, from: Data(contentsOf: configURL))
let lib = try SpriteLibrary.load(configURL: configURL)
check(lib.animations.count == config.animations.count, "all configured animations load")
let whitemon = try SpriteLibrary.load(configURL: URL(fileURLWithPath: "Resources/whitemon.json"))
check(Set(whitemon.animations.keys) == Set(lib.animations.keys), "Whitemon covers every existing action")
check(whitemon.name == "Whitemon", "Whitemon has its own character library")
check(whitemon.animations.values.reduce(0) { $0 + $1.frames.count } == 480, "all 480 newly drawn Whitemon frames are mapped")
check(whitemon.anim("land").duration <= 0.28, "Whitemon landing sequence fits the physics landing state")
let whitemon2 = try SpriteLibrary.load(configURL: URL(fileURLWithPath: "Resources/whitemon2.json"))
check(whitemon.sizeFactor == 1 && whitemon2.sizeFactor == 1.2, "Whitemon 2 uses the selected 1.2× size")
check(Set(whitemon2.animations.keys) == Set(lib.animations.keys), "Whitemon 2 covers every existing action")
check(whitemon2.name == "Whitemon 2" && whitemon2.evolution?.into == "whitemon3" && whitemon2.evolution?.at == 90, "Whitemon 2 evolves into Whitemon 3 at 90%")
check(whitemon2.anim("land").duration <= 0.28, "Whitemon 2 landing sequence fits the physics landing state")
check(Set(whitemon2.animations.values.flatMap { $0.frames.map(ObjectIdentifier.init) }).count == 480, "all 480 new Whitemon 2 drawings are used")
check(whitemon2.anim("run").fps == 18 && whitemon2.anim("run").faces == .left, "Whitemon 2 dash timing and direction")
check(whitemon2.effects.count == 12, "Whitemon 2 shares the particle effects")
check(whitemon.evolution?.into == "whitemon2" && whitemon.evolution?.at == 90, "Whitemon evolves at 90%")
check(whitemon2.startingNeeds?.hunger == 50 && whitemon2.startingNeeds?.energy == 50 && whitemon2.startingNeeds?.happiness == 50, "Whitemon 2 starts half full")
check(whitemon.devolution == nil && lib.devolution == nil, "the first stage and the original pet never devolve")
check(lib.evolution == nil && lib.startingNeeds == nil, "the original pet neither evolves nor starts hungry")
let whitemon3 = try SpriteLibrary.load(configURL: URL(fileURLWithPath: "Resources/whitemon3.json"))
check(whitemon3.name == "Whitemon 3" && whitemon3.evolution == nil, "Whitemon 3 is the final stage")
for stage in [whitemon2, whitemon3, whitemon3.tinted(hue: 0.4)] {
    check(stage.devolution?.into == "whitemon" && stage.devolution?.at == 10, "\(stage.name) returns to Whitemon at 10%")
}
check(!whitemon3.flightOnly && whitemon3.sizeFactor == 1.2, "Whitemon 3 uses normal interactions at the same 1.2× size as Whitemon 2")
check(!whitemon.flightOnly && !whitemon2.flightOnly && !lib.flightOnly, "earlier characters keep ordinary movement")
check(!whitemon3.tinted(hue: 0.4).flightOnly && whitemon3.tinted(hue: 0.4).sizeFactor == 1.2,
      "tinting preserves normal interactions and the selected scale")
check(Set(whitemon3.animations.keys) == Set(lib.animations.keys), "Whitemon 3 covers every action")
check(whitemon3.anim("run").fps == 18 && whitemon3.anim("run").faces == .left, "Whitemon 3 air dash timing and direction")
check(Set(whitemon3.animations.values.flatMap { $0.frames.map(ObjectIdentifier.init) }).count == 480, "all 480 Whitemon 3 drawings are used")
let blonde = try SpriteLibrary.load(configURL: URL(fileURLWithPath: "Resources/blonde.json"))
check(blonde.name == "Blonde Girl" && blonde.sizeFactor == 1, "Blonde Girl has her own identity and ordinary size")
check(Set(blonde.animations.keys) == Set(lib.animations.keys), "Blonde Girl covers all 60 actions")
check(!blonde.flightOnly && blonde.evolution == nil && blonde.devolution == nil, "Blonde Girl uses ordinary action physics")
check(blonde.anim("land").duration <= 0.28, "Blonde Girl landing fits the physics timing")
check(blonde.effects.count == 12, "Blonde Girl includes every interaction effect")
for lib in [lib, whitemon, whitemon2, whitemon3, blonde] {
for (name, animation) in lib.animations {
    check(!animation.frames.isEmpty, "\(name) has frames")
    if animation.loop { check(animation.frames.count >= 6, "\(name) has a full animation cycle") }
    if !animation.loop {
        check(animation.frame(at: animation.duration + 10) === animation.frames.last!,
              "\(name) holds its final frame when non-looping")
    }
    for frame in animation.frames {
        check(frame.mask.count == frame.width * frame.height, "\(name) mask dimensions")
        check(frame.mask.contains { $0 > 240 }, "\(name) has solid artwork")
        let clear = frame.mask.filter { $0 < 8 }.count
        check(Double(clear) / Double(frame.mask.count) > 0.15, "\(name) has a transparent background")
        check(frame.width == animation.frames[0].width && frame.height == animation.frames[0].height,
              "\(name) uses consistent cell sizes")
        if lib.name == "Whitemon 2" || lib.name == "Whitemon 3" || lib.name == "Blonde Girl" {
            check(frame.anchorX > 0 && frame.anchorX < CGFloat(frame.width), "\(name) has an in-cell registration anchor")
        } else {
            check(frame.anchorX == animation.frames[0].anchorX, "\(name) uses a shared horizontal anchor")
        }
        if lib.name == "Blonde Girl" || lib.name == "Whitemon 3" && name == "fall" {
            let bottom = frame.mask.lastIndex(where: { $0 > 32 })! / frame.width + 1
            check(abs(CGFloat(frame.height - bottom) - frame.anchorY) < 1,
                  "Airborne descent registers every body's bottom to prevent a loop jump")
        } else if animation.loop {
            check(frame.anchorY == animation.frames[0].anchorY, "\(name) uses a shared loop baseline")
        }
        var edgeIsClear = true
        for x in 0..<frame.width {
            edgeIsClear = edgeIsClear && frame.mask[x] < 33 && frame.mask[(frame.height - 1) * frame.width + x] < 33
        }
        for y in 0..<frame.height {
            edgeIsClear = edgeIsClear && frame.mask[y * frame.width] < 33 && frame.mask[(y + 1) * frame.width - 1] < 33
        }
        check(edgeIsClear, "\(name) keeps hair, hands and props within its cell")
    }
    if animation.loop {
        for i in animation.frames.indices {
            let a = animation.frames[i], b = animation.frames[(i + 1) % animation.frames.count]
            guard a.mask.count == b.mask.count else { continue }
            var intersection = 0, union = 0
            // Compare the silhouettes at their actual rendered origins. A crop
            // against the atlas edge can legitimately have a different anchor.
            let dx = Int((b.anchorX - a.anchorX).rounded())
            let dy = Int((a.anchorY - b.anchorY).rounded())
            for y in min(0, -dy)..<max(a.height, b.height - dy) {
            for x in min(0, -dx)..<max(a.width, b.width - dx) {
                let bx = x + dx, by = y + dy
                let aa = x >= 0 && x < a.width && y >= 0 && y < a.height && a.mask[y * a.width + x] > 127
                let bb = bx >= 0 && bx < b.width && by >= 0 && by < b.height && b.mask[by * b.width + bx] > 127
                if aa && bb { intersection += 1 }
                if aa || bb { union += 1 }
            }
            }
            check(Double(intersection) / Double(max(1, union)) > (lib.name.hasPrefix("Whitemon") || lib.name == "Blonde Girl" ? 0.55 : 0.38),
                  "\(lib.name) \(name) frame \(i) matches next pose including loop seam (overlap \(Double(intersection) / Double(max(1, union))))")
        }
    }
}
}
for character in [whitemon, whitemon2, whitemon3, blonde] {
for (name, animation) in character.animations {
    let drawings = Set(animation.frames.compactMap { $0.image.dataProvider?.data as Data? })
    check(animation.frames.count == 8, "\(character.name) \(name) has all eight authored poses")
    check(drawings.count == 8, "\(character.name) \(name) contains eight distinct drawings")
}
}
check(lib.effects.count == 12, "all particle effects load")
for (name, frame) in lib.effects {
    check(frame.mask.contains { $0 == 0 }, "\(name) effect has transparency")
    check(frame.mask.contains { $0 > 240 }, "\(name) effect has opaque artwork")
}
// Known head pixels immediately below captions on the real sheet.
let main = SheetSlicer(url: URL(fileURLWithPath: "Resources/sheet-main.png"), tolerance: 40)!
for (x, y) in [(580, 46), (1252, 48), (60, 43)] {
    check(main.alpha[y * main.width + x] > 200, "head preserved beneath caption at \(x),\(y) (alpha \(main.alpha[y * main.width + x]))")
}

let flying = lib.anim("fly"), hovering = lib.anim("hover")
check(flying.frames.count == 8 && flying.fps == 12, "flight has eight matching frames at 12 fps")
check(hovering.frames.count == flying.frames.count, "hover uses the same flight cycle")
for (i, frame) in flying.frames.enumerated() {
    check(frame.width == flying.frames[0].width && frame.height == flying.frames[0].height,
          "flight frame \(i) keeps a fixed canvas")
    check(frame.anchorX == flying.frames[0].anchorX, "flight frame \(i) keeps a fixed anchor")
    check(frame === hovering.frames[i], "hover shares flight frame \(i)")
    var edges = [UInt8]()
    for x in 0..<frame.width {
        edges.append(frame.mask[x])
        edges.append(frame.mask[(frame.height - 1) * frame.width + x])
    }
    for y in 0..<frame.height {
        edges.append(frame.mask[y * frame.width])
        edges.append(frame.mask[(y + 1) * frame.width - 1])
    }
    check(edges.allSatisfy { $0 < 10 }, "flight frame \(i) has transparent padding, no clipped artwork")
}
check(flying.frame(at: flying.duration) === flying.frames[0], "flight loops cleanly")

for motion in [SpriteMotion.breathe, .walk, .run, .tap] {
    let first = motion.sample(at: 0, duration: 1)
    let last = motion.sample(at: 1, duration: 1)
    check(abs(first.lift - last.lift) < 0.00001 && abs(first.stretch - last.stretch) < 0.00001,
          "\(motion) continuous motion joins at the loop boundary")
    for i in 0...120 {
        let value = motion.sample(at: Double(i) / 120, duration: 1)
        check(value.lift >= 0 && value.stretch > 0.95 && value.stretch < 1.05,
              "\(motion) stays above the floor and avoids excessive scaling")
    }
}
check(SpriteMotion.walk.sample(at: 0.25, duration: 1).lift > 0,
      "walking moves continuously between sprite changes")

let badConfig: [String: Any] = [
    "sheet": "alpha-fixture.png",
    "sections": ["sample": ["frames": [[0,0,80,80]], "trim": false]],
    "animations": ["idle": ["frames": ["sample:0"]], "broken": ["frames": ["sample:99"]]],
]
let badURL = URL(fileURLWithPath: "build/validation/invalid-reference.json")
try JSONSerialization.data(withJSONObject: badConfig).write(to: badURL)
do {
    _ = try SpriteLibrary.load(configURL: badURL)
    check(false, "out-of-range frames must fail instead of silently using another sprite")
} catch {
    check(error.localizedDescription.contains("invalid frames"), "invalid frame reports an actionable error")
}

print(failures == 0 ? "PASS: matte, captions, authored alpha, 300 animations, 480 drawings per Whitemon stage and Blonde Girl, timing, effects and loop seams" : "\(failures) failures")
exit(failures == 0 ? 0 : 1)
