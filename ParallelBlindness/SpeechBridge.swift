import AVFoundation
import UIKit

/// Native text-to-speech for the game. The bundled HTML's
/// `speechSynthesis.speak(...)` calls are forwarded here by the injected
/// bridge script in WebView.swift, so every character line is spoken by
/// AVSpeechSynthesizer with the pitch and rate the game chose.
final class SpeechBridge: NSObject, ObservableObject {
    static let shared = SpeechBridge()

    private let synthesizer = AVSpeechSynthesizer()
    @Published var lastSpoken: String = ""

    override init() {
        super.init()
        synthesizer.delegate = self
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    func speak(text: String, pitch: Double, rate: Double, volume: Double, voiceName: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: trimmed)
        // Web pitch is centred on 1.0 (0 to 2); AVSpeech pitchMultiplier is 0.5 to 2.0.
        utterance.pitchMultiplier = Float(min(max(pitch, 0.5), 2.0))
        // Web rate is centred on 1.0; map onto the AVSpeech rate range.
        let base = Double(AVSpeechUtteranceDefaultSpeechRate)
        utterance.rate = Float(min(max(base * rate, Double(AVSpeechUtteranceMinimumSpeechRate)),
                                   Double(AVSpeechUtteranceMaximumSpeechRate)))
        utterance.volume = Float(min(max(volume, 0.0), 1.0))
        if let voiceName, !voiceName.isEmpty,
           let match = AVSpeechSynthesisVoice.speechVoices().first(where: { $0.name == voiceName }) {
            utterance.voice = match
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: "en-NZ")
                ?? AVSpeechSynthesisVoice(language: "en-AU")
                ?? AVSpeechSynthesisVoice(language: "en-GB")
        }
        lastSpoken = trimmed
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    func pause() {
        synthesizer.pauseSpeaking(at: .word)
    }

    func resume() {
        synthesizer.continueSpeaking()
    }

    var isSpeaking: Bool { synthesizer.isSpeaking }
}

extension SpeechBridge: AVSpeechSynthesizerDelegate {}

/// Haptic feedback for button presses and game events sent from the HTML.
enum Haptics {
    static func play(_ style: String) {
        switch style {
        case "success":
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case "warning":
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case "error":
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        case "heavy":
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case "medium":
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case "rigid":
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        case "soft":
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        default:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}
