import Foundation
import AVFoundation

@main
struct VoiceTests {
    static func main() {
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() { fatalError(message) }
        }

        var gate = VoiceCooldown()
        check(gate.allows(.click, at: 0), "First interaction must be audible")
        gate.started(.click, at: 0)
        check(!gate.allows(.pet, at: 1), "Different pets/actions must share one voice channel")
        check(!gate.allows(.click, at: 20), "Elapsed cooldown must not interrupt active speech")
        gate.finished(at: 1)
        check(!gate.allows(.fly, at: 1.49), "Leave a brief pause after each line")
        check(gate.allows(.fly, at: 1.5), "An unrelated action can speak after the pause")
        check(!gate.allows(.click, at: 1.9), "Repeated clicking must remain rate-limited")
        check(gate.allows(.click, at: 2), "Click cooldown must eventually release")
        check(!gate.allows(.click, at: 3, minGap: 4), "A longer requested cooldown must be respected")
        gate.started(.pet, at: 3)
        gate.finished(at: 4)
        check(!gate.allows(.pet, at: 6.9), "Petting must not chatter continuously")
        check(gate.allows(.pet, at: 7), "Petting can speak again after four seconds")
        gate.started(.fly, at: 7)
        gate.finished(at: 7.1) // also the path for mute, cancellation and playback failure
        check(gate.allows(.eat, at: 7.6), "Cancellation must release the shared channel")

        let lines = VoiceCue.allCases.flatMap(\.lines)
        check(Set(lines.map(\.id)).count == lines.count, "Audio filenames must be unique")
        for line in lines {
            check(!line.text.isEmpty, "Every cue needs a spoken reaction")
            check((0.5...2).contains(line.pitch), "Pitch must be valid for AVSpeechUtterance")
            check((AVSpeechUtteranceMinimumSpeechRate...AVSpeechUtteranceMaximumSpeechRate).contains(line.rate), "Speech rate must be valid")
        }
        if let voice = PetVoice.preferredVoice() {
            check(voice.gender == .female && voice.language.hasPrefix("en"), "Use an English feminine voice")
            let utterance = lines[0].utterance(voice: voice, volume: 0.42)
            check(utterance.voice?.identifier == voice.identifier, "Keep the selected voice")
            check(utterance.pitchMultiplier == lines[0].pitch, "Apply the character pitch")
            print("Available voice: \(voice.name)")
        }
        print("PASS: \(lines.count) reactions, shared channel, cooldowns, cancellation and voice settings")
    }
}
