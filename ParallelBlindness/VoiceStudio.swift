import AVFoundation
import Combine
import Foundation

/// Native expressive TTS casting: 14 characters, each with voice picker,
/// pitch, rate, volume and test. Saved on device. No cloning; Charlie's
/// WAV imports stay ship-empty slots.
final class VoiceStudio: ObservableObject {
    static let shared = VoiceStudio()

    struct CharacterVoice: Codable {
        var voiceID: String = ""
        var pitch: Double = 1.0
        var rate: Double = 1.0
        var volume: Double = 1.0
    }

    static let mainCharacters = ["Narrator", "Charlie", "Parallel Charlie", "Aunty Treena",
                             "Uncle Basil", "Michael", "Kara", "Saralee", "Tatare",
                             "Chairman", "Caretaker", "Tash", "District Nurse", "Juniper"]
    /// Main cast plus 60 encourageable NPCs: every voice assignable.
    static var characters: [String] { mainCharacters + NPCRoster.names }

    @Published var settings: [String: CharacterVoice] = [:]

    private init() {
        if let data = UserDefaults.standard.data(forKey: "pb-voice-studio"),
           let decoded = try? JSONDecoder().decode([String: CharacterVoice].self, from: data) {
            settings = decoded
        }
        let presets: [String: (Double, Double)] = [
            "Narrator": (0.95, 0.98), "Charlie": (1.0, 1.0), "Parallel Charlie": (1.08, 1.02),
            "Aunty Treena": (1.12, 0.96), "Uncle Basil": (0.82, 0.9), "Michael": (1.05, 1.05),
            "Kara": (1.18, 1.02), "Saralee": (1.1, 0.95), "Tatare": (1.2, 1.05),
            "Chairman": (0.9, 0.94), "Caretaker": (0.85, 0.92), "Tash": (1.15, 1.06),
            "District Nurse": (1.05, 0.97), "Juniper": (1.02, 1.0),
        ]
        for (index, name) in Self.characters.enumerated() where settings[name] == nil {
            let preset = presets[name] ?? (0.85 + Double(index % 12) * 0.05, 0.92 + Double(index % 7) * 0.03)
            settings[name] = CharacterVoice(pitch: preset.0, rate: preset.1)
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: "pb-voice-studio")
        }
    }

    /// ALL installed system voices, including Charlie's cloned voices
    /// from ToBe Said and any other TTS app that registers system-wide.
    /// English first, then every other language by name. No WAV imports
    /// needed for cloned voices; they appear here as installed voices.
    private var cachedVoices: [AVSpeechSynthesisVoice]?

    var cachedVoiceCount: Int? { cachedVoices?.count }

    func refreshVoices() {
        cachedVoices = nil
        objectWillChange.send()
        preloadVoices()
    }

    /// Enumerate/sort installed voices in the background at startup so
    /// opening Voice selections never freezes or waits silently.
    func preloadVoices() {
        guard cachedVoices == nil else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let voices = Self.sortedVoices()
            DispatchQueue.main.async {
                guard let self, self.cachedVoices == nil else { return }
                self.cachedVoices = voices
                self.objectWillChange.send()
            }
        }
    }

    private static func sortedVoices() -> [AVSpeechSynthesisVoice] {
        let order = ["en-NZ", "en-AU", "en-GB", "en-US"]
        return AVSpeechSynthesisVoice.speechVoices().sorted {
            let a = order.firstIndex(of: $0.language) ?? ($0.language.hasPrefix("en") ? 50 : 99)
            let b = order.firstIndex(of: $1.language) ?? ($1.language.hasPrefix("en") ? 50 : 99)
            if a != b { return a < b }
            if $0.language != $1.language { return $0.language < $1.language }
            return $0.name < $1.name
        }
    }

    var availableVoices: [AVSpeechSynthesisVoice] {
        if let cachedVoices { return cachedVoices }
        let voices = Self.sortedVoices()
        cachedVoices = voices
        return voices
    }

    func voiceName(for character: String) -> String {
        let id = settings[character]?.voiceID ?? ""
        if id.isEmpty { return "Default en-NZ" }
        return availableVoices.first(where: { $0.identifier == id })?.name ?? "Saved voice"
    }

    func selectVoice(_ voiceID: String, for character: String) {
        if settings[character] == nil { settings[character] = CharacterVoice() }
        settings[character]?.voiceID = voiceID
        save()
        test(character)
    }

    /// Charlie's own created voice files (e.g. from his ToBe voice app).
    /// We never clone voices; we only play files Charlie imports.
    /// Folder: Documents/voices/<Character>/  File named after the line
    /// slug plays instead of TTS; test.wav plays for Test.
    static func voiceFolder(_ character: String) -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("voices").appendingPathComponent(character)
    }

    static func slug(_ text: String) -> String {
        let lowered = text.lowercased()
        let kept = lowered.map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return String(kept).split(separator: "-").joined(separator: "-")
    }

    private var wavPlayer: AVAudioPlayer?

    func playImportedWAV(character: String, text: String) -> Bool {
        let folder = Self.voiceFolder(character)
        let candidates = [Self.slug(text) + ".wav", Self.slug(text) + ".mp3", "test.wav", "test.mp3"]
        for name in candidates {
            let url = folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path),
               let player = try? AVAudioPlayer(contentsOf: url) {
                wavPlayer = player
                player.play()
                return true
            }
        }
        return false
    }

    func importedVoiceFiles(_ character: String) -> [String] {
        let folder = Self.voiceFolder(character)
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    func importVoiceWAV(character: String, from url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        guard ["wav", "mp3", "m4a", "aiff"].contains(ext) else {
            return "Error: \(url.lastPathComponent) is not a WAV/MP3/M4A/AIFF voice file."
        }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let folder = Self.voiceFolder(character)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appendingPathComponent(url.lastPathComponent)
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: url, to: destination)
            return "Imported \(url.lastPathComponent) for \(character). Your created voice will play for matching lines and Test."
        } catch {
            return "Error importing voice: \(error.localizedDescription)"
        }
    }

    func speak(_ text: String, character: String, interrupt: Bool = true) {
        if playImportedWAV(character: character, text: text) { return }
        let key = Self.characters.contains(character) ? character : "Narrator"
        let setting = settings[key] ?? CharacterVoice()
        SpeechBridge.shared.speak(text: text, pitch: setting.pitch, rate: setting.rate,
                                  volume: setting.volume,
                                  voiceName: setting.voiceID.isEmpty ? nil : setting.voiceID,
                                  interrupt: interrupt)
    }

    func test(_ character: String) {
        speak("\(character) here. Twice the awesomeness, ready when you are.", character: character)
    }
}
