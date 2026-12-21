import Combine
import Foundation
import UniformTypeIdentifiers

/// Ship-empty personal import slots. Charlie imports his own files;
/// nothing personal or proprietary is bundled in the app.
struct ImportSlot: Identifiable {
    let id: String
    let title: String
    let detail: String
    let folder: String
    let acceptedExtensions: [String]
}

enum ImportSlots {
    static let all: [ImportSlot] = [
        ImportSlot(id: "song153", title: "Song 153 MP3",
                   detail: "Your own copy, for the Chapter Two meeting scene.",
                   folder: "songs", acceptedExtensions: ["mp3", "m4a", "wav"]),
        ImportSlot(id: "webswing", title: "Web swing video",
                   detail: "Michael's video of the accessible park web swing.",
                   folder: "videos", acceptedExtensions: ["mp4", "mov", "m4v"]),
        ImportSlot(id: "voices", title: "Voice WAVs",
                   detail: "Your recorded lines for Charlie and Parallel Charlie.",
                   folder: "voices", acceptedExtensions: ["wav", "mp3", "m4a", "aiff"]),
        ImportSlot(id: "soundfont", title: "Soundfont SF2",
                   detail: "Your own SF2 for music and instruments.",
                   folder: "soundfonts", acceptedExtensions: ["sf2", "sf3"]),
        ImportSlot(id: "midi", title: "MIDI files",
                   detail: "Your own MIDIs for the soundtrack.",
                   folder: "midi", acceptedExtensions: ["mid", "midi"]),
        ImportSlot(id: "sonar", title: "Manamon sonar WAVs",
                   detail: "wall_north.wav, wall_east.wav, wall_south.wav, wall_west.wav, land.wav, water.wav override generated sonar.",
                   folder: "sonar", acceptedExtensions: ["wav"]),
        ImportSlot(id: "disc", title: "PS1-style disc sounds",
                   detail: "Your own disc_boot.wav, disc_loading.wav, disc_door.wav, disc_cutscene.wav, disc_menu.wav, disc_bootlogo.wav, logo_liferocks.wav, logo_museai.wav override the generated disc and boot-logo sounds.",
                   folder: "disc", acceptedExtensions: ["wav", "mp3", "m4a", "aiff"]),
        ImportSlot(id: "beacons", title: "Beacon loops",
                   detail: "loop_npc.wav, loop_door.wav, loop_chest.wav, loop_healing.wav, loop_shop.wav, loop_object.wav override the generated Joyomon-style beacon loops.",
                   folder: "beacons", acceptedExtensions: ["wav"]),
        ImportSlot(id: "sounds", title: "Sounds pack",
                   detail: "A zip or audio files to replace game sounds.",
                   folder: "sounds", acceptedExtensions: ["zip", "wav", "mp3", "ogg", "m4a"]),
    ]
}

final class ImportManager: ObservableObject {
    @Published var status: String = "No imports yet this session."
    @Published var imported: [String] = []

    static func fileSize(atPath path: String) -> Int64 {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let size = attributes[.size] as? NSNumber else { return 0 }
        return size.int64Value
    }

    var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private func announceStatus(_ text: String) {
        status = text
        VoiceStudio.shared.speak(text, character: "Parallel Charlie", interrupt: true)
    }

    /// Scan import folders off the main thread; never a silent wait.
    func refresh(announce: Bool = false) {
        if announce { announceStatus("Loading imported files. Checking every import folder.") }
        let documents = documentsURL
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var found: [String] = []
            for slot in ImportSlots.all {
                let dir = documents.appendingPathComponent(slot.folder, isDirectory: true)
                let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
                for file in files.sorted() {
                    let path = dir.appendingPathComponent(file).path
                    let size = Self.fileSize(atPath: path)
                    found.append("\(slot.title): \(file), \(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))")
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.imported = found
                if announce {
                    self.announceStatus("Imported files loaded. \(found.count) file\(found.count == 1 ? "" : "s") found.")
                }
            }
        }
    }

    /// Copies a picked file into the slot folder off the main thread,
    /// with spoken progress at start, success and failure. Validates
    /// by extension after picking, so no file is greyed out.
    func importFile(_ url: URL, into slot: ImportSlot) {
        let ext = url.pathExtension.lowercased()
        guard slot.acceptedExtensions.contains(ext) else {
            announceStatus("Error: \(url.lastPathComponent) is a .\(ext) file. \(slot.title) accepts \(slot.acceptedExtensions.joined(separator: ", ")). Nothing was imported.")
            Haptics.play("error")
            return
        }
        announceStatus("Importing \(url.lastPathComponent) into \(slot.title). Please wait, disc seeking.")
        NativeAudio.shared.disc(.loading)
        let documents = documentsURL
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            do {
                let dir = documents.appendingPathComponent(slot.folder, isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let destination = dir.appendingPathComponent(url.lastPathComponent)
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: url, to: destination)
                let size = Self.fileSize(atPath: destination.path)
                DispatchQueue.main.async {
                    guard let self else { return }
                    NativeAudio.shared.stopDiscLoading()
                    self.announceStatus("Imported \(url.lastPathComponent) into \(slot.title), \(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)).")
                    Haptics.play("success")
                    self.refresh()
                }
            } catch {
                DispatchQueue.main.async {
                    guard let self else { return }
                    NativeAudio.shared.stopDiscLoading()
                    self.announceStatus("Error importing \(url.lastPathComponent): \(error.localizedDescription)")
                    Haptics.play("error")
                }
            }
        }
    }

    func deleteAllImports() {
        announceStatus("Deleting imported files. Please wait.")
        let documents = documentsURL
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for slot in ImportSlots.all {
                let dir = documents.appendingPathComponent(slot.folder, isDirectory: true)
                try? FileManager.default.removeItem(at: dir)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.announceStatus("All imported files deleted. The game itself is unchanged.")
                self.refresh()
            }
        }
    }
}
