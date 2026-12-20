import Combine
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
        // Do not activate an audio session at init: voices must work even
        // if the game audio engine is unavailable (e.g. LiveContainer).
    }

    func speak(text: String, pitch: Double, rate: Double, volume: Double, voiceName: String?, interrupt: Bool = false) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers])
        try? session.setActive(true)
        let utterance = AVSpeechUtterance(string: trimmed)
        // Web pitch is centred on 1.0 (0 to 2); AVSpeech pitchMultiplier is 0.5 to 2.0.
        utterance.pitchMultiplier = Float(min(max(pitch, 0.5), 2.0))
        // Web rate is centred on 1.0; map onto the AVSpeech rate range.
        let base = Double(AVSpeechUtteranceDefaultSpeechRate)
        utterance.rate = Float(min(max(base * rate, Double(AVSpeechUtteranceMinimumSpeechRate)),
                                   Double(AVSpeechUtteranceMaximumSpeechRate)))
        utterance.volume = Float(min(max(volume, 0.0), 1.0))
        if let voiceName, !voiceName.isEmpty,
           let match = AVSpeechSynthesisVoice.speechVoices().first(where: {
               $0.identifier == voiceName || $0.name == voiceName
           }) {
            utterance.voice = match
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: "en-NZ")
                ?? AVSpeechSynthesisVoice(language: "en-AU")
                ?? AVSpeechSynthesisVoice(language: "en-GB")
        }
        lastSpoken = trimmed
        if interrupt { synthesizer.stopSpeaking(at: .immediate) }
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

/// Haptic feedback: DualSense when connected, iPad/iPhone otherwise.
enum Haptics {
    static func play(_ style: String, intensity: Double = 1.0) {
        DualSenseHaptics.play(style, intensity: intensity)
    }
}
