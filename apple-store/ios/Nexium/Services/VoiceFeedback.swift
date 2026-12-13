import AVFoundation
import Foundation

/// Short Spanish confirmation after a patch changes the game container.
/// Apply and restore are the two moments the user cannot see directly, so the
/// phone says them out loud instead of relying on a toast behind the app.
enum VoiceFeedback {
    private static let lock = NSLock()
    private static var synthesizer: AVSpeechSynthesizer?

    static func announce(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }

        DispatchQueue.main.async {
            lock.lock()
            let engine = synthesizer ?? AVSpeechSynthesizer()
            synthesizer = engine
            if engine.isSpeaking {
                engine.stopSpeaking(at: .immediate)
            }
            lock.unlock()

            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try? session.setActive(true, options: [])

            let utterance = AVSpeechUtterance(string: clean)
            utterance.voice = AVSpeechSynthesisVoice(language: "es-ES")
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate
            utterance.pitchMultiplier = 1.0
            utterance.volume = 1.0
            engine.speak(utterance)
        }
    }
}
