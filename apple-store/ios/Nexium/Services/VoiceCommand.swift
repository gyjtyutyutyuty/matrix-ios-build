import AVFoundation
import Foundation
import Speech

/// One-shot voice trigger for the selected patch. Tap the mic, say
/// "activar" or "activate", and the card runs the same `PatchRunner` path as
/// the button. Recognition stays on device when the phone supports it.
@MainActor
final class VoiceCommand: ObservableObject {
    static let shared = VoiceCommand()

    @Published private(set) var listening = false

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "es-ES"))
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var timeout: DispatchWorkItem?
    private var tapInstalled = false
    private var fired = false

    func listen(onKeyword: @escaping () -> Void, onError: @escaping (String) -> Void) {
        guard !listening else {
            stop()
            return
        }
        fired = false

        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard let self else { return }
                guard status == .authorized else {
                    onError("Permite el reconocimiento de voz en Ajustes.")
                    return
                }
                AVAudioApplication.requestRecordPermission { granted in
                    DispatchQueue.main.async {
                        guard granted else {
                            onError("Permite el micrófono en Ajustes.")
                            return
                        }
                        self.begin(onKeyword: onKeyword, onError: onError)
                    }
                }
            }
        }
    }

    func stop() {
        timeout?.cancel()
        timeout = nil

        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if engine.isRunning {
            engine.stop()
        }
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        listening = false
    }

    private func begin(onKeyword: @escaping () -> Void, onError: @escaping (String) -> Void) {
        guard let recognizer, recognizer.isAvailable else {
            onError("Reconocimiento de voz no disponible.")
            return
        }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try session.setActive(true, options: [])
        } catch {
            onError("No pude abrir el micrófono.")
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        self.request = request

        let input = engine.inputNode
        if tapInstalled {
            input.removeTap(onBus: 0)
            tapInstalled = false
        }
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        tapInstalled = true

        engine.prepare()
        do {
            try engine.start()
        } catch {
            stop()
            onError("No pude abrir el micrófono.")
            return
        }
        listening = true

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            let text = result?.bestTranscription.formattedString.lowercased() ?? ""
            let hit = text.contains("activar") || text.contains("activate")

            DispatchQueue.main.async {
                if hit, !self.fired {
                    self.fired = true
                    Haptics.success()
                    self.stop()
                    onKeyword()
                    return
                }
                if error != nil || result?.isFinal == true {
                    let wasListening = self.listening
                    self.stop()
                    if wasListening, !self.fired {
                        onError("No escuché «activar».")
                    }
                }
            }
        }

        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.listening, !self.fired else { return }
            self.stop()
            onError("No escuché «activar».")
        }
        self.timeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 9, execute: timeout)
    }
}
