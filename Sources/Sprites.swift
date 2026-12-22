import AppKit
import CoreImage

// MARK: - Config (pet.json)

struct SectionSpec: Decodable {
    let region: [Double]?     // x0, y0, x1, y1 in sheet pixels (top-left origin)
    let count: Int?           // how many frames the section holds
    let frames: [[Double]]?   // or: one x0, y0, x1, y1 rect per frame
    let erase: [[Double]]?    // areas left out of this section's frames: rects or x,y polygons
    let scale: Double?        // size correction so the character stays the same size across sections
    let sheet: String?        // id from "sheets" when the frames live on another sheet
    let trim: Bool?           // false keeps explicit animation cells registered to the same baseline
    let anchorX: Double?      // fixed centre in cell pixels when trim is false
    let anchorXs: [Double]?   // per-frame registration when a crop meets a sheet boundary
    let anchorY: Double?      // pixels from cell bottom to the shared foot baseline
    let anchorYs: [Double]?   // optional per-frame ground anchors for a getting-up sequence
}

struct AnimSpec: Decodable {
    let frames: [String]      // "section:0-3,5" entries, played in order
    let fps: Double?
    let loop: Bool?
    let faces: String?        // "left", "right" or "front": which way the drawing looks
    let motion: SpriteMotion?
}

/// A change of species. As `evolution` it happens once hunger, energy and happiness have all risen
/// to `at` percent; as `devolution`, once any one of them has fallen to it.
struct Evolution: Decodable {
    let into: String
    let at: Double
}

/// Needs (percent) a pet begins this stage with, whether newly summoned or changed from another
/// stage. Without them a stage change keeps the needs it had; saved pets always keep their own.
struct StartingNeeds: Decodable {
    let hunger: Double
    let energy: Double
    let happiness: Double
}

struct PetConfig: Decodable {
    let name: String?
    let evolution: Evolution?
    let devolution: Evolution?
    let startingNeeds: StartingNeeds?
    let sheet: String
    /// Extra sheets by id, for sections that say "sheet": "<id>".
    let sheets: [String: String]?
    /// Areas to blank out on the extra sheets, by sheet id (like "exclude" for the main one).
    let sheetExclude: [String: [[Double]]]?
    /// Optional pre-cut transparent copy of the sheet (made with --prepare-cutout); used when present.
    let cutout: String?
    let tolerance: Double?
    let strongThreshold: Double?
    let baseHeight: Double?   // pixel height of a standing idle frame, before species sizing
    let sizeFactor: Double?   // species multiplier for the Size setting; defaults to 1
    let flightOnly: Bool?    // all movement, rest and activities stay airborne
    let bodyHalfWidth: Double? // collision half-width as a fraction of the rendered standing height
    let exclude: [[Double]]?
    /// [x0,y0,x1,y1] areas where dark smudges drawn around the art are peeled off (cutout only).
    let cleanDark: [[Double]]?
    let sections: [String: SectionSpec]
    let effects: [String: [Double]]?
    let effectsSheet: String?
    let animations: [String: AnimSpec]
}

// MARK: - Frames & animations

final class Frame {
    let image: CGImage
    let mask: [UInt8]
    let width: Int
    let height: Int
    let anchorX: CGFloat      // pixels from the left edge (the character's centre line)
    let scale: CGFloat        // section size correction
    let anchorY: CGFloat

    init(image: CGImage, mask: [UInt8], width: Int, height: Int, anchorX: CGFloat, scale: CGFloat, anchorY: CGFloat = 0) {
        self.image = image; self.mask = mask; self.width = width; self.height = height
        self.anchorX = anchorX; self.scale = scale
        self.anchorY = anchorY
    }

    func alpha(px x: Int, _ y: Int) -> UInt8 {
        guard x >= 0, y >= 0, x < width, y < height else { return 0 }
        return mask[y * width + x]
    }
}

enum Facing { case left, right, front }

/// Continuous movement between the drawings; feet meet the baseline at each step.
enum SpriteMotion: String, Decodable {
    case none, breathe, walk, run, tap

    func sample(at time: Double, duration: Double) -> (lift: CGFloat, stretch: CGFloat) {
        let phase = CGFloat(time / max(duration, 0.001)) * 2 * .pi
        switch self {
        case .none: return (0, 1)
        case .breathe: return (0, 1 + 0.008 * sin(phase))
        case .walk: return (0.7 * (1 - cos(phase * 2)), 1)
        case .run: return (1.5 * (1 - cos(phase * 2)), 1 + 0.012 * sin(phase * 2))
        case .tap: return (0, 1 + 0.012 * sin(phase * 4))     // busy hands: typing, gaming, munching
        }
    }
}

final class Animation {
    let name: String
    let frames: [Frame]
    let fps: Double
    let loop: Bool
    let faces: Facing
    let motion: SpriteMotion

    init(name: String, frames: [Frame], fps: Double, loop: Bool, faces: Facing, motion: SpriteMotion = .none) {
        self.name = name; self.frames = frames; self.fps = fps; self.loop = loop; self.faces = faces
        self.motion = motion
    }

    var duration: Double { Double(frames.count) / fps }

    func frame(at t: Double) -> Frame {
        let i = Int(max(0, t) * fps)
        return loop ? frames[i % frames.count] : frames[min(i, frames.count - 1)]
    }
}

// MARK: - Library

enum SpriteError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
}

final class SpriteLibrary {
    let name: String
    let animations: [String: Animation]
    let effects: [String: Frame]
    let baseHeight: CGFloat
    let sizeFactor: CGFloat
    let flightOnly: Bool
    /// Largest frame extent in sheet pixels (after section scaling); sizes the pet's window.
    let maxExtent: CGFloat
    let hue: CGFloat
    let bodyHalfWidth: CGFloat
    let evolution: Evolution?
    let devolution: Evolution?
    let startingNeeds: StartingNeeds?

    private init(name: String, animations: [String: Animation], effects: [String: Frame], baseHeight: CGFloat, hue: CGFloat,
                 sizeFactor: CGFloat, flightOnly: Bool, bodyHalfWidth: CGFloat, evolution: Evolution?, devolution: Evolution?, startingNeeds: StartingNeeds?) {
        self.name = name
        self.animations = animations
        self.effects = effects
        self.baseHeight = baseHeight
        self.sizeFactor = sizeFactor
        self.flightOnly = flightOnly
        self.hue = hue
        self.bodyHalfWidth = bodyHalfWidth
        self.evolution = evolution
        self.devolution = devolution
        self.startingNeeds = startingNeeds
        var m: CGFloat = 0
        for a in animations.values { for f in a.frames { m = max(m, CGFloat(max(f.width, f.height)) * f.scale) } }
        maxExtent = m
    }

    func anim(_ name: String) -> Animation { animations[name] ?? animations["idle"]! }
    func has(_ name: String) -> Bool { animations[name] != nil }

    static func load(configURL: URL) throws -> SpriteLibrary {
        let data = try Data(contentsOf: configURL)
        let cfg = try JSONDecoder().decode(PetConfig.self, from: data)
        guard (cfg.sizeFactor ?? 1).isFinite, (cfg.sizeFactor ?? 1) > 0 else {
            throw SpriteError.message("sizeFactor must be a finite positive number")
        }
        let dir = configURL.deletingLastPathComponent()
        func rects(_ list: [[Double]]?) -> [CGRect] {
            (list ?? []).filter { $0.count == 4 }.map { CGRect(x: $0[0], y: $0[1], width: $0[2] - $0[0], height: $0[3] - $0[1]) }
        }
        var slicers: [String: SheetSlicer] = [:]
        func slicer(_ id: String?) throws -> SheetSlicer {
            let key = id ?? "main"
            if let s = slicers[key] { return s }
            var url: URL
            let exclude: [CGRect]
            if key == "main" {
                url = dir.appendingPathComponent(cfg.sheet)
                if let c = cfg.cutout, ProcessInfo.processInfo.environment["PET_IGNORE_CUTOUT"] == nil {
                    let u = dir.appendingPathComponent(c)
                    if FileManager.default.fileExists(atPath: u.path) { url = u }
                }
                exclude = rects(cfg.exclude)
            } else {
                guard let file = cfg.sheets?[key] else { throw SpriteError.message("pet.json has no sheet called \"\(key)\"") }
                url = dir.appendingPathComponent(file)
                exclude = rects(cfg.sheetExclude?[key])
            }
            guard let s = SheetSlicer(url: url, tolerance: cfg.tolerance ?? 16, exclude: exclude,
                                      strongThreshold: Float(cfg.strongThreshold ?? 48)) else {
                throw SpriteError.message("Couldn't read the sprite sheet at \(url.path)")
            }
            slicers[key] = s
            return s
        }
        let effectSlicer = try slicer(cfg.effectsSheet)
        var sections: [String: [Frame]] = [:]
        for (name, s) in cfg.sections {
            let sl = try slicer(s.sheet)
            // Each erase entry is a rect (x0, y0, x1, y1) or a polygon (x, y pairs).
            sl.erase = (s.erase ?? []).compactMap { v -> CGPath? in
                if v.count == 4 { return CGPath(rect: CGRect(x: v[0], y: v[1], width: v[2] - v[0], height: v[3] - v[1]), transform: nil) }
                guard v.count >= 6, v.count % 2 == 0 else { return nil }
                let p = CGMutablePath()
                p.addLines(between: stride(from: 0, to: v.count, by: 2).map { CGPoint(x: v[$0], y: v[$0 + 1]) })
                p.closeSubpath()
                return p
            }
            defer { sl.erase = [] }
            var cut: [SheetSlicer.Slice] = []
            if let list = s.frames {
                for (index, rect) in rects(list).enumerated() {
                    guard let frame = sl.slice(rect: rect, trim: s.trim ?? true) else {
                        throw SpriteError.message("Empty sprite cell: \(name):\(index)")
                    }
                    cut.append(frame)
                }
                guard cut.count == list.count else { throw SpriteError.message("Invalid frame rectangle in \(name)") }
            } else if let reg = s.region, reg.count == 4 {
                let r = CGRect(x: reg[0], y: reg[1], width: reg[2] - reg[0], height: reg[3] - reg[1])
                cut = sl.slices(region: r, count: s.count ?? 1)
            }
            if let anchors = s.anchorYs, anchors.count != cut.count {
                throw SpriteError.message("Section \(name) needs one ground anchor per frame")
            }
            if let anchors = s.anchorXs, anchors.count != cut.count {
                throw SpriteError.message("Section \(name) needs one horizontal anchor per frame")
            }
            sections[name] = cut.enumerated().map { index, slice in
                Frame(image: slice.image, mask: slice.mask, width: Int(slice.rect.width), height: Int(slice.rect.height),
                      anchorX: s.trim == false ? CGFloat(s.anchorXs?[index] ?? s.anchorX ?? Double(slice.rect.width / 2)) : slice.anchorX,
                      scale: CGFloat(s.scale ?? 1), anchorY: CGFloat(s.anchorYs?[index] ?? s.anchorY ?? 0))
            }
        }
        var effects: [String: Frame] = [:]
        for (name, r) in cfg.effects ?? [:] where r.count == 4 {
            if let s = effectSlicer.slice(rect: CGRect(x: r[0], y: r[1], width: r[2], height: r[3]), effect: true) {
                effects[name] = Frame(image: s.image, mask: s.mask, width: Int(s.rect.width), height: Int(s.rect.height),
                                      anchorX: s.anchorX, scale: 1)
            }
        }
        var anims: [String: Animation] = [:]
        for (name, spec) in cfg.animations {
            var frames: [Frame] = []
            for entry in spec.frames {
                let parts = entry.split(separator: ":", maxSplits: 1).map(String.init)
                guard let list = sections[parts[0]], !list.isEmpty else {
                    throw SpriteError.message("Animation \(name) refers to missing section \(parts[0])")
                }
                let indices = parts.count > 1 ? parseIndices(parts[1]) : Array(0..<list.count)
                guard !indices.isEmpty, indices.allSatisfy({ $0 >= 0 && $0 < list.count }) else {
                    throw SpriteError.message("Animation \(name) has invalid frames: \(entry)")
                }
                frames += indices.map { list[$0] }
            }
            guard !frames.isEmpty, (spec.fps ?? 6) > 0 else {
                throw SpriteError.message("Animation \(name) needs frames and a positive frame rate")
            }
            let faces: Facing = spec.faces == "left" ? .left : spec.faces == "right" ? .right : .front
            anims[name] = Animation(name: name, frames: frames, fps: spec.fps ?? 6, loop: spec.loop ?? true,
                                    faces: faces, motion: spec.motion ?? .none)
        }
        guard anims["idle"] != nil else { throw SpriteError.message("pet.json needs an \"idle\" animation") }
        if let e = cfg.evolution, !(1...100).contains(e.at) {
            throw SpriteError.message("\(cfg.name ?? "Pet")'s evolution \"at\" must be between 1 and 100")
        }
        if let d = cfg.devolution, !(0..<(cfg.evolution?.at ?? 100)).contains(d.at) {
            throw SpriteError.message("\(cfg.name ?? "Pet")'s devolution \"at\" must be 0 or more, and below its evolution \"at\"")
        }
        return SpriteLibrary(name: cfg.name ?? "Pet", animations: anims, effects: effects,
                             baseHeight: CGFloat(cfg.baseHeight ?? 125), hue: 0,
                             sizeFactor: CGFloat(cfg.sizeFactor ?? 1),
                             flightOnly: cfg.flightOnly ?? false,
                             bodyHalfWidth: CGFloat(cfg.bodyHalfWidth ?? 0.27),
                             evolution: cfg.evolution, devolution: cfg.devolution, startingNeeds: cfg.startingNeeds)
    }

    /// "0-3,5,9-7" -> [0,1,2,3,5,9,8,7]
    private static func parseIndices(_ s: String) -> [Int] {
        var out: [Int] = []
        for part in s.split(separator: ",") {
            let r = part.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            if r.count == 2 { out += r[0] <= r[1] ? Array(r[0]...r[1]) : Array((r[1]...r[0]).reversed()) }
            else if r.count == 1 { out.append(r[0]) }
        }
        return out
    }

    /// A copy whose character frames are hue-rotated (effects keep their colours). Used for friends.
    func tinted(hue: CGFloat) -> SpriteLibrary {
        guard hue != 0 else { return self }
        let ctx = CIContext(options: [.useSoftwareRenderer: false])
        var cache: [ObjectIdentifier: Frame] = [:]
        func tint(_ f: Frame) -> Frame {
            if let c = cache[ObjectIdentifier(f)] { return c }
            let ci = CIImage(cgImage: f.image).applyingFilter("CIHueAdjust", parameters: [kCIInputAngleKey: hue])
            let img = ctx.createCGImage(ci, from: CGRect(x: 0, y: 0, width: f.width, height: f.height)) ?? f.image
            let t = Frame(image: img, mask: f.mask, width: f.width, height: f.height, anchorX: f.anchorX,
                          scale: f.scale, anchorY: f.anchorY)
            cache[ObjectIdentifier(f)] = t
            return t
        }
        var anims: [String: Animation] = [:]
        for (k, a) in animations {
            anims[k] = Animation(name: a.name, frames: a.frames.map(tint), fps: a.fps, loop: a.loop,
                                 faces: a.faces, motion: a.motion)
        }
        return SpriteLibrary(name: name, animations: anims, effects: effects, baseHeight: baseHeight, hue: hue,
                             sizeFactor: sizeFactor, flightOnly: flightOnly, bodyHalfWidth: bodyHalfWidth, evolution: evolution, devolution: devolution, startingNeeds: startingNeeds)
    }
}
