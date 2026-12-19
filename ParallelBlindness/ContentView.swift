import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var status: String = "Loading Parallel Blindness…"
    @State private var showingImports = false
    @StateObject private var imports = ImportManager()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GameWebView(status: $status)
                Divider()
                Text(status)
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .accessibilityLabel("Status. \(status)")
            }
            .navigationTitle("Parallel Blindness")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Stop speech") {
                        SpeechBridge.shared.stop()
                        status = "Speech stopped."
                    }
                    .accessibilityHint("Stops the native character voices immediately.")

                    Button("Test voice") {
                        SpeechBridge.shared.speak(
                            text: "Parallel Charlie here. Twice the awesomeness, ready when you are.",
                            pitch: 1.05, rate: 1.0, volume: 1.0, voiceName: nil)
                        Haptics.play("success")
                    }
                    .accessibilityHint("Speaks a test line with the native voice and a success haptic.")

                    Button("Import files") {
                        imports.refresh()
                        showingImports = true
                    }
                    .accessibilityHint("Import your Song 153 MP3, web swing video, voice WAVs, soundfont, MIDIs or sounds pack.")
                }
            }
            .sheet(isPresented: $showingImports) {
                ImportView(imports: imports)
            }
            .onAppear { imports.refresh() }
        }
    }
}

struct ImportView: View {
    @ObservedObject var imports: ImportManager
    @Environment(\.dismiss) private var dismiss
    @State private var pickingSlot: ImportSlot?

    var body: some View {
        NavigationStack {
            List {
                Section("Import slots, ship empty") {
                    ForEach(ImportSlots.all) { slot in
                        Button {
                            pickingSlot = slot
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(slot.title)
                                Text(slot.detail)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityLabel("Import \(slot.title). \(slot.detail)")
                    }
                }

                Section("Status") {
                    Text(imports.status)
                        .accessibilityLabel("Import status. \(imports.status)")
                }

                Section("Imported files") {
                    if imports.imported.isEmpty {
                        Text("Nothing imported yet.")
                    } else {
                        ForEach(imports.imported, id: \.self) { line in
                            Text(line)
                        }
                    }
                    Button("Delete all imported files", role: .destructive) {
                        imports.deleteAllImports()
                    }
                    .accessibilityHint("Removes every imported file. The game itself is unchanged.")
                }
            }
            .navigationTitle("Import files")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: Binding(
                    get: { pickingSlot != nil },
                    set: { if !$0 { pickingSlot = nil } }
                ),
                allowedContentTypes: [.item],
                allowsMultipleSelection: false
            ) { result in
                guard let slot = pickingSlot else { return }
                pickingSlot = nil
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        imports.importFile(url, into: slot)
                    } else {
                        imports.status = "Error: no file was selected."
                    }
                case .failure(let error):
                    imports.status = "Error picking a file: \(error.localizedDescription)"
                    Haptics.play("error")
                }
            }
        }
    }
}
