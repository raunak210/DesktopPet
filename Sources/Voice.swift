import AppKit
import AVFoundation

/// Short, original reactions; stable IDs also name optional bundled recordings.
enum VoiceCue: String, CaseIterable {
    case click, happy, pet, jump, fly, eat, play, hurt, annoyed, pickup, giggle, greeting

    var lines: [VoiceLine] {
        switch self {
        case .click: return [
            VoiceLine("click-1", "Hee hee!", pitch: 1.32, rate: 0.51),
            VoiceLine("click-2", "Hi hi!", pitch: 1.28, rate: 0.53)]
        case .happy: return [
            VoiceLine("happy-1", "Yay!", pitch: 1.38, rate: 0.53),
            VoiceLine("happy-2", "Yippee!", pitch: 1.32, rate: 0.54)]
        case .pet: return [
            VoiceLine("pet-1", "Hee hee!", pitch: 1.25, rate: 0.46),
            VoiceLine("pet-2", "So cozy!", pitch: 1.23, rate: 0.47)]
        case .jump: return [
            VoiceLine("jump-1", "Hup!", pitch: 1.36, rate: 0.55),
            VoiceLine("jump-2", "Whee!", pitch: 1.42, rate: 0.54)]
        case .fly: return [
            VoiceLine("fly-1", "Up we go!", pitch: 1.32, rate: 0.52),
            VoiceLine("fly-2", "Let's fly!", pitch: 1.30, rate: 0.53)]
        case .eat: return [
            VoiceLine("eat-1", "Yummy!", pitch: 1.30, rate: 0.49),
            VoiceLine("eat-2", "Nom nom!", pitch: 1.27, rate: 0.48)]
        case .play: return [VoiceLine("play-1", "Catch!", pitch: 1.35, rate: 0.54)]
        case .hurt: return [
            VoiceLine("hurt-1", "Oof!", pitch: 1.18, rate: 0.46),
            VoiceLine("hurt-2", "Oopsie!", pitch: 1.25, rate: 0.50)]
        case .annoyed: return [
            VoiceLine("annoyed-1", "Hey!", pitch: 1.18, rate: 0.45),
            VoiceLine("annoyed-2", "No fair!", pitch: 1.20, rate: 0.46)]
        case .pickup: return [
            VoiceLine("pickup-1", "Oh!", pitch: 1.38, rate: 0.52),
            VoiceLine("pickup-2", "Easy!", pitch: 1.28, rate: 0.50)]
        case .giggle: return [VoiceLine("giggle-1", "Hee hee hee!", pitch: 1.30, rate: 0.52)]
        case .greeting: return [VoiceLine("greeting-1", "Hi there!", pitch: 1.28, rate: 0.51)]
        }
    }

    var minGap: TimeInterval {
        switch self {
        case .pet, .annoyed, .hurt: return 4
        case .fly, .greeting: return 5
        case .eat, .play, .giggle: return 3
        default: return 2
        }
    }
}

struct VoiceLine {
    let id: String
    let text: String
    let pitch: Float
    let rate: Float

    init(_ id: String, _ text: String, pitch: Float, rate: Float) {
        self.id = id; self.text = text; self.pitch = pitch; self.rate = rate
    }

    func utterance(voice: AVSpeechSynthesisVoice, volume: Float) -> AVSpeechUtterance {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.pitchMultiplier = pitch
        utterance.rate = rate
        utterance.volume = volume
        utterance.preUtteranceDelay = 0
        utterance.postUtteranceDelay = 0
        return utterance
    }
}

/// One channel across all pets: events during speech are dropped, never queued.
struct VoiceCooldown {
    private(set) var busy = false
    private var lastPlayed: [VoiceCue: TimeInterval] = [:]
    private var availableAt: TimeInterval = 0

    func allows(_ cue: VoiceCue, at time: TimeInterval, minGap: TimeInterval = 0) -> Bool {
        guard !busy, time >= availableAt else { return false }
        return lastPlayed[cue].map { time - $0 >= max(cue.minGap, minGap) } ?? true
    }

    mutating func started(_ cue: VoiceCue, at time: TimeInterval) {
        busy = true
        lastPlayed[cue] = time
    }

    mutating func finished(at time: TimeInterval) {
        busy = false
        availableAt = time + 0.5
    }
}

enum Sfx {
    static func play(_ cue: VoiceCue, volume: Float = 0.42, minGap: TimeInterval = 0) {
        DispatchQueue.main.async {
            PetVoice.shared.play(cue, volume: volume, minGap: minGap)
        }
    }

    static func preview() {
        DispatchQueue.main.async { PetVoice.shared.preview() }
    }
}

/// Uses bundled recordings when present; otherwise synthesizes locally with macOS.
/// No account, microphone, network request or extra runtime dependency is needed.
@MainActor
final class PetVoice: NSObject, AVSpeechSynthesizerDelegate, NSSoundDelegate {
    static let shared = PetVoice()
    private let synthesizer = AVSpeechSynthesizer()
    private let voice = PetVoice.preferredVoice()
    private var cooldown = VoiceCooldown()
    private var previousLine: [VoiceCue: String] = [:]
    private var sound: NSSound?
    private var utterance: AVSpeechUtterance?
    private var timeout: DispatchWorkItem?
    /// Bundled recordings by line ID, looked up once on first use.
    private lazy var recordings: [String: URL] = Self.findRecordings()

    nonisolated static func preferredVoice() -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        // Keep one voice for every reaction. Prefer higher-quality installed variants.
        let english = voices.filter { $0.language.hasPrefix("en") && $0.gender == .female }
        for name in ["Samantha", "Shelley", "Karen"] {
            if let voice = english.filter({ $0.name.hasPrefix(name) }).max(by: { $0.quality.rawValue < $1.quality.rawValue }) {
                return voice
            }
        }
        return english.max(by: { $0.quality.rawValue < $1.quality.rawValue })
    }

    override private init() {
        super.init()
        synthesizer.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .petSettingsChanged, object: nil)
    }

    func play(_ cue: VoiceCue, volume: Float, minGap: TimeInterval) {
        guard Settings.shared.sounds, cooldown.allows(cue, at: now, minGap: minGap) else { return }
        // A cue with any recording uses only its recordings, so one action never mixes
        // a recorded voice with the synthesized one.
        let recorded = cue.lines.filter { recordings[$0.id] != nil }
        let pool = recorded.isEmpty ? cue.lines : recorded
        let alternatives = pool.filter { $0.id != previousLine[cue] }
        guard let line = (alternatives.isEmpty ? pool : alternatives).randomElement() else { return }
        let level = min(1, max(0, volume))
        guard level > 0 else { return }
        if let url = recordings[line.id], let recording = NSSound(contentsOf: url, byReference: false) {
            recording.volume = level
            recording.delegate = self
            sound = recording
            cooldown.started(cue, at: now)
            guard recording.play() else { finish(); return }
        } else if let voice {
            let speech = line.utterance(voice: voice, volume: level)
            utterance = speech
            cooldown.started(cue, at: now)
            synthesizer.speak(speech)
        } else { return }
        previousLine[cue] = line.id
        // Recover if the OS audio service disappears without a completion callback.
        let work = DispatchWorkItem { [weak self] in self?.stop() }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
    }

    func preview() {
        guard Settings.shared.sounds else { return }
        stop()
        cooldown = VoiceCooldown()
        // Preview the voice she actually uses: a recorded cue when there is one.
        let cue = [VoiceCue.greeting, .giggle, .happy, .click].first { cue in cue.lines.contains { recordings[$0.id] != nil } }
        play(cue ?? .greeting, volume: 0.42, minGap: 0)
    }

    /// Finds `voice-<line-id>.wav` for every line. Empty, unreadable or overlong files are skipped.
    private static func findRecordings() -> [String: URL] {
        let executable = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let roots = [Bundle.main.resourceURL,
                     executable.appendingPathComponent("../Resources"),
                     URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources")]
        var found: [String: URL] = [:]
        for line in VoiceCue.allCases.flatMap(\.lines) {
            for root in roots.compactMap({ $0 }) {
                let url = root.appendingPathComponent("voice-\(line.id).wav")
                guard FileManager.default.fileExists(atPath: url.path),
                      let sound = NSSound(contentsOf: url, byReference: false),
                      sound.duration > 0.05, sound.duration <= 5 else { continue }
                found[line.id] = url
                break
            }
        }
        return found
    }

    @objc private func settingsChanged() {
        if !Settings.shared.sounds { stop() }
    }

    private func stop() {
        // Clear identities first so delayed cancellation callbacks cannot end a new line.
        let playing = sound
        finish()
        playing?.stop()
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func finish() {
        timeout?.cancel()
        timeout = nil
        sound = nil
        utterance = nil
        cooldown.finished(at: now)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let completed = ObjectIdentifier(utterance)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.utterance.map(ObjectIdentifier.init) == completed else { return }
            self.finish()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        self.speechSynthesizer(synthesizer, didFinish: utterance)
    }

    nonisolated func sound(_ sound: NSSound, didFinishPlaying flag: Bool) {
        let completed = ObjectIdentifier(sound)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.sound.map(ObjectIdentifier.init) == completed else { return }
            self.finish()
        }
    }
}
