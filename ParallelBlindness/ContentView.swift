import SwiftUI
import UniformTypeIdentifiers

/// Native Parallel Blindness: full Swift game like Joyomon.
/// HTML build remains only as a fallback in Settings.
struct ContentView: View {
    @StateObject private var game = NativeGame()
    @StateObject private var imports = ImportManager()
    @State private var showingMenu = false
    @State private var showingVoices = false
    @State private var showingChapters = false
    @State private var showingSettings = false
    @State private var showingImports = false
    @State private var showingHTML = false
    @State private var showingChat = false
    @State private var chatTopic = ""
    @State private var htmlStatus = "HTML fallback"
    @State private var started = false
    @State private var booted = false
    @State private var bootStage = "Disc tray open. Parallel Blindness disc ready."
    /// 0 disc ready, 1 LifeRocks Ltd logo, 2 MuseAI cooperation
    /// logo, 3 Parallel Blindness portal-rings disc boot.
    @State private var bootLogoStage = 0

    var body: some View {
        if !booted {
            bootView
        } else {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Parallel Blindness")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("Native RPG. Chapter \(game.chapterNumber): \(game.chapter.title). \(game.room.name).")
                        .font(.headline)
                    Text(game.panel)
                        .accessibilityLabel("Story. \(game.panel)")
                    Text("Quest: \(game.questText)")
                        .font(.subheadline)
                    Text("Gold \(game.gold). Facing \(game.facing.rawValue). Surface \(game.room.surface). Party: " +
                         game.party.map { "\($0.name) level \($0.level), HP \($0.hp) of \($0.maxHP)" }.joined(separator: "; "))
                        .font(.footnote)
                    Text(game.status)
                        .font(.footnote)
                        .accessibilityLabel("Status. \(game.status)")

                    if !started {
                        Button("Play with voices") {
                            started = true
                            NativeAudio.shared.start()
                            NativeAudio.shared.disc(.loading)
                            game.continueGame(playLoading: false)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityHint("Starts the native game with character voices, music, sonar and footsteps.")
                        Button("Voice selections") { showingVoices = true }
                            .buttonStyle(.bordered)
                        Button("New game chapter one") {
                            started = true
                            NativeAudio.shared.disc(.loading)
                            game.startChapter(1, playLoading: false)
                        }
                        .buttonStyle(.bordered)
                    }

                    if let battle = game.battle {
                        battleView(battle)
                    } else {
                        movementPad
                        actionRow
                    }

                    HStack {
                        Button("Menu") { showingMenu = true }
                        Button("Chapters") { showingChapters = true }
                        Button("Voices") { showingVoices = true }
                    }
                    .buttonStyle(.bordered)
                    Button("Settings — voices, sonar, music, haptics") { showingSettings = true }
                        .buttonStyle(.borderedProminent)
                        .accessibilityHint("Opens settings with per-character voice selections, sonar, music and haptics.")

                    Text(DualSenseHaptics.controllerDescription)
                        .font(.footnote)
                    Text(NativeAudio.shared.musicStatus)
                    Text("CC0 music and sounds, licence log in app files. Music keeps playing through disc loading, doors and cutscenes — no ducking, no stopping; adjust volumes here.")
                        .font(.footnote)
                        .font(.footnote)
                }
                .padding()
            }
            .navigationTitle("Parallel Blindness")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Stop speech") { SpeechBridge.shared.stop() }
                    Button("Test voice") { VoiceStudio.shared.test("Parallel Charlie") }
                    Button("Import files") {
                        imports.refresh()
                        showingImports = true
                    }
                }
            }
            .sheet(isPresented: $showingMenu, onDismiss: { if started { NativeAudio.shared.disc(.menuReturn) } }) { MenuView(game: game) }
            .sheet(isPresented: $showingChat) {
                NavigationStack {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Chat with Parallel Charlie").font(.headline)
                        Text("Nearby: " + game.rosterHere().map { "\($0.npc.name) (\($0.npc.mood))" }.joined(separator: ", "))
                            .font(.footnote)
                        ForEach(game.chatLog, id: \.self) { line in Text(line) }
                        TextField("Ask about encouragement, portal, eeffoc, voices…", text: $chatTopic)
                            .textFieldStyle(.roundedBorder)
                        Button("Send") {
                            game.chat(chatTopic.isEmpty ? "hello" : chatTopic)
                            chatTopic = ""
                        }
                        .buttonStyle(.borderedProminent)
                        Spacer()
                    }
                    .padding()
                    .navigationTitle("Chat")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingChat = false }
                        }
                    }
                }
            }
            .sheet(isPresented: $showingVoices, onDismiss: { if started { NativeAudio.shared.disc(.menuReturn) } }) { VoiceStudioView() }
            .sheet(isPresented: $showingChapters) { ChaptersView(game: game, started: $started) }
            .sheet(isPresented: $showingSettings, onDismiss: { if started { NativeAudio.shared.disc(.menuReturn) } }) {
                SettingsView(game: game, showingHTML: $showingHTML)
            }
            .sheet(isPresented: $showingImports, onDismiss: { if started { NativeAudio.shared.disc(.menuReturn) } }) { ImportView(imports: imports) }
            .sheet(isPresented: $showingHTML) {
                NavigationStack {
                    GameWebView(status: $htmlStatus)
                        .navigationTitle("HTML fallback")
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showingHTML = false }
                            }
                        }
                }
            }
            .onAppear { imports.refresh() }
        }
        }
    }

    /// First screen: original disc-console boot homage. Two portal
    /// rings and two Charlies, drawn in SwiftUI — no Sony logo, text
    /// or sounds. Fully spoken for VoiceOver.
    private var bootView: some View {
        VStack(spacing: 22) {
            Spacer()
            if bootLogoStage == 1 {
                // LifeRocks Ltd visual logo: rising sun over a heart.
                ZStack {
                    Circle().fill(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                        .frame(width: 150, height: 150)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 72)).foregroundColor(.red)
                        .offset(y: 14)
                }
                .accessibilityHidden(true)
                Text("LifeRocks Ltd")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("Life rocks.")
                    .font(.headline)
            } else if bootLogoStage == 2 {
                // MuseAI cooperation visual logo: sparkle constellation.
                ZStack {
                    Image(systemName: "sparkles")
                        .font(.system(size: 110)).foregroundColor(.purple)
                    Image(systemName: "star.fill")
                        .font(.system(size: 34)).foregroundColor(.orange)
                        .offset(x: 74, y: -52)
                    Image(systemName: "star.fill")
                        .font(.system(size: 24)).foregroundColor(.blue)
                        .offset(x: -78, y: 44)
                }
                .accessibilityHidden(true)
                Text("in cooperation with")
                    .font(.headline)
                Text("MuseAI")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
            } else {
            ZStack {
                Circle().stroke(LinearGradient(colors: [.purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 10)
                    .frame(width: 170, height: 170).offset(x: -34)
                Circle().stroke(LinearGradient(colors: [.orange, .pink], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 10)
                    .frame(width: 170, height: 170).offset(x: 34)
                Circle().fill(Color.primary).frame(width: 26, height: 26).offset(x: -20, y: 6)
                Circle().fill(Color.primary).frame(width: 26, height: 26).offset(x: 20, y: 6)
            }
            .accessibilityHidden(true)
            Text("Parallel Blindness")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Twice the awesomeness, on one disc.")
                .font(.headline)
            }
            Text(bootStage)
                .accessibilityLabel("Boot status. \(bootStage)")
            Button("Insert disc and boot") { bootDisc() }
                .buttonStyle(.borderedProminent)
                .accessibilityHint("Plays the boot logos: LifeRocks Ltd, in cooperation with MuseAI, then the original disc boot with tray, spin-up, laser seeking and the Parallel Blindness chime, music playing underneath. Then the main menu appears.")
            Button("Skip boot") {
                NativeAudio.shared.playMusic(theme: "home")
                booted = true
            }
                .buttonStyle(.bordered)
            Spacer()
        }
        .padding()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(bootLogoStage == 1 ? "LifeRocks Ltd logo. A red heart over a rising yellow-orange sun. Life rocks."
                : bootLogoStage == 2 ? "In cooperation with MuseAI logo. Purple sparkles with orange and blue stars."
                : "Parallel Blindness boot screen. Logo: two overlapping portal rings, one purple and blue, one orange and pink, with two Charlies side by side in the middle.")
    }

    private func bootDisc() {
        NativeAudio.shared.start()
        // Music first, then the disc loads over it — Charlie wants
        // music playing whilst it's loading, no ducking, no stopping.
        NativeAudio.shared.playMusic(theme: "home")
        // Opening logos over the music, each visual, audio and spoken:
        // LifeRocks Ltd, then in cooperation with MuseAI, then the
        // Parallel Blindness disc boot itself.
        bootLogoStage = 1
        bootStage = "LifeRocks Ltd."
        NativeAudio.shared.logo(.lifeRocks)
        VoiceStudio.shared.speak("LifeRocks Ltd. Life rocks.", character: "Parallel Charlie")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.1) {
            bootLogoStage = 2
            bootStage = "In cooperation with MuseAI."
            NativeAudio.shared.logo(.museAI)
            VoiceStudio.shared.speak("In cooperation with MuseAI.", character: "Parallel Charlie")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
            bootLogoStage = 3
            NativeAudio.shared.disc(.bootLogo)
            bootStage = "Tray closing. Disc spinning up."
            VoiceStudio.shared.speak("Parallel Blindness. Disc loading.", character: "Parallel Charlie")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.4) { bootStage = "Laser seeking. Reading the disc." }
        DispatchQueue.main.asyncAfter(deadline: .now() + 7.0) { bootStage = "Parallel Blindness." }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.4) {
            booted = true
            VoiceStudio.shared.speak("Parallel Blindness. Main menu. Play with voices, voice selections, or new game chapter one.", character: "Parallel Charlie")
        }
    }

    private var movementPad: some View {
        VStack(spacing: 8) {
            HStack {
                Spacer()
                Button("North") { game.move(.north) }
                Spacer()
            }
            HStack {
                Button("West") { game.move(.west) }
                Button("Turn left") { game.turn(left: true) }
                Button("Interact") { game.interact() }
                    .buttonStyle(.borderedProminent)
                Button("Turn right") { game.turn(left: false) }
                Button("East") { game.move(.east) }
            }
            HStack {
                Spacer()
                Button("South") { game.move(.south) }
                Spacer()
            }
        }
        .buttonStyle(.bordered)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Movement pad. North, west, east, south, turn left, turn right, interact.")
    }

    private var actionRow: some View {
        HStack {
            Button("Talk") { game.interact() }
            Button("Encourage") { game.encourage() }
            Button("Chat") { showingChat = true }
            Button("Examine") { game.examine() }
            Button("Listen") { game.listen() }
            Button("Scan") { _ = game.scan() }
            Button("Complete chapter") { game.completeChapter() }
        }
        .buttonStyle(.bordered)
    }

    private func battleView(_ battle: BattleState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Battle: \(battle.enemy), level \(battle.enemyLevel), HP \(battle.enemyHP) of \(battle.enemyMaxHP)")
                .font(.headline)
            Text(battle.log)
            HStack {
                Button("Hug") { game.battleMove("Hug") }
                Button("Eeffoc Splash") { game.battleMove("Eeffoc Splash") }
                Button("Steady Breath") { game.battleMove("Steady Breath") }
                Button("Courage") { game.battleMove("Courage") }
                Button("Flee") { game.battleMove("Flee") }
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .background(Color.secondary.opacity(0.12))
        .cornerRadius(12)
    }
}

struct MenuView: View {
    @ObservedObject var game: NativeGame
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Party") {
                    ForEach(game.party) { member in
                        Text("\(member.name), level \(member.level), HP \(member.hp) of \(member.maxHP), XP \(member.xp)")
                    }
                    Text("Steadiness \(game.steadiness), Courage \(game.courage), Love for Life \(game.love), Body Comfort \(game.body)")
                    Text("Gold \(game.gold). Hidden treasures \(game.hiddenFound.count) of 200.")
                }
                Section("Bag pockets") {
                    ForEach(["Status", "Items", "Key Items"], id: \.self) { pocket in
                        Text(pocket).font(.headline)
                        ForEach(Items.all.filter { $0.pocket == pocket }) { item in
                            HStack {
                                Text("\(item.name) x\(game.inventory[item.id] ?? 0). \(item.detail)")
                                Spacer()
                                Button("Use") { game.useItem(item) }
                                    .disabled((game.inventory[item.id] ?? 0) == 0)
                            }
                        }
                    }
                }
                Section("Shop — buy and sell") {
                    ForEach(Items.all.filter { $0.price > 0 }) { item in
                        HStack {
                            Text("\(item.name), \(item.price) gold")
                            Spacer()
                            Button("Buy") { game.buy(item) }
                            Button("Sell") { game.sell(item) }
                        }
                    }
                }
                Section("Quest") {
                    Text(game.questText)
                    Button("Scan surroundings") { _ = game.scan() }
                    Button("Start a gentle battle") { game.startBattle() }
                }
                Section("Save slots") {
                    ForEach(1...3, id: \.self) { slot in
                        HStack {
                            Text(game.slotSummary(slot))
                            Spacer()
                            Button("Save") { game.saveSlot(slot) }
                            Button("Load") {
                                if let save = game.loadSlot(slot) {
                                    NativeAudio.shared.disc(.loading)
                                    game.apply(save)
                                    game.announce("Loaded slot \(slot). Chapter \(game.chapterNumber), \(game.room.name).")
                                } else {
                                    game.announce("Slot \(slot) is empty.", speak: false)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Menu")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct VoiceStudioView: View {
    @ObservedObject private var studio = VoiceStudio.shared
    @Environment(\.dismiss) private var dismiss
    @State private var importingCharacter: String?
    @State private var importStatus = "Import your own created narrator/character WAVs (for example from ToBe). We never clone voices; we only play your files."

    var body: some View {
        NavigationStack {
            List {
                ForEach(VoiceStudio.characters, id: \.self) { character in
                    Section(character) {
                        Picker("Voice", selection: Binding(
                            get: { studio.settings[character]?.voiceID ?? "" },
                            set: { studio.settings[character]?.voiceID = $0; studio.save() }
                        )) {
                            Text("Default en-NZ").tag("")
                            ForEach(studio.availableVoices, id: \.identifier) { voice in
                                Text("\(voice.name), \(voice.language)").tag(voice.identifier)
                            }
                        }
                        HStack {
                            Text("Pitch")
                            Slider(value: Binding(
                                get: { studio.settings[character]?.pitch ?? 1 },
                                set: { studio.settings[character]?.pitch = $0; studio.save() }
                            ), in: 0.5...2.0)
                        }
                        HStack {
                            Text("Rate")
                            Slider(value: Binding(
                                get: { studio.settings[character]?.rate ?? 1 },
                                set: { studio.settings[character]?.rate = $0; studio.save() }
                            ), in: 0.6...1.6)
                        }
                        HStack {
                            Text("Volume")
                            Slider(value: Binding(
                                get: { studio.settings[character]?.volume ?? 1 },
                                set: { studio.settings[character]?.volume = $0; studio.save() }
                            ), in: 0...1)
                        }
                        Button("Test \(character)") { studio.test(character) }
                        Button("Import WAV voice for \(character)") { importingCharacter = character }
                        Text("Installed voices available: \(studio.availableVoices.count), including ToBe Said cloned voices. Imported WAVs: \(studio.importedVoiceFiles(character).isEmpty ? "none" : studio.importedVoiceFiles(character).joined(separator: ", "))")
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Voice selections")
            .safeAreaInset(edge: .bottom) {
                Text(importStatus).font(.footnote).padding()
            }
            .fileImporter(
                isPresented: Binding(
                    get: { importingCharacter != nil },
                    set: { if !$0 { importingCharacter = nil } }
                ),
                allowedContentTypes: [.item],
                allowsMultipleSelection: false
            ) { result in
                guard let character = importingCharacter else { return }
                importingCharacter = nil
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        importStatus = studio.importVoiceWAV(character: character, from: url)
                    }
                case .failure(let error):
                    importStatus = "Error picking voice file: \(error.localizedDescription)"
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct ChaptersView: View {
    @ObservedObject var game: NativeGame
    @Binding var started: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(ChapterCatalogue.all, id: \.number) { entry in
                    Button {
                        started = true
                        game.startChapter(entry.number)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading) {
                            Text("Chapter \(entry.number): \(entry.title)\(entry.number > game.unlocked ? " — locked" : "")\(game.completed.contains(entry.number) ? " — complete" : "")")
                            Text(entry.act).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .disabled(entry.number > game.unlocked)
                }
            }
            .navigationTitle("200 chapters")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var game: NativeGame
    @Binding var showingHTML: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var musicVolume = Double(NativeAudio.shared.musicVolume)
    @State private var musicMuted = NativeAudio.shared.musicMuted
    @State private var sonarVolume = Double(NativeAudio.shared.sonarVolume)
    @State private var footstepVolume = Double(NativeAudio.shared.footstepVolume)
    @State private var discOn = NativeAudio.shared.discSoundsOn
    @State private var discVolume = Double(NativeAudio.shared.discVolume)

    var body: some View {
        NavigationStack {
            List {
                Section("Voice selections") {
                    NavigationLink("Choose character voices") { VoiceStudioView() }
                        .accessibilityHint("Per character installed voice picker, pitch, rate, volume and test. Saved on device.")
                    Text("14 main characters plus 60 encourageable NPCs. More than 53 voices to cast, Charlie.")
                        .font(.footnote)
                }
                Section("Speech and descriptions") {
                    Toggle("Auto-speak scenes", isOn: $game.autoSpeak)
                    Picker("Description intensity", selection: $game.descriptionIntensity) {
                        Text("Gentle").tag("Gentle")
                        Text("Vivid").tag("Vivid")
                        Text("Graphic").tag("Graphic")
                    }
                }
                Section("Manamon sonar") {
                    Toggle("Cardinal wall sonar", isOn: $game.sonarOn)
                        .onChange(of: game.sonarOn) { _ in game.updateSonar() }
                    HStack {
                        Text("Sonar volume")
                        Slider(value: $sonarVolume, in: 0...1)
                            .onChange(of: sonarVolume) { value in
                                NativeAudio.shared.sonarVolume = Float(value)
                                game.updateSonar()
                            }
                    }
                    Picker("Sonar range steps", selection: $game.sonarRange) {
                        Text("4").tag(4); Text("6").tag(6); Text("8").tag(8); Text("12").tag(12)
                    }
                    .onChange(of: game.sonarRange) { _ in game.updateSonar() }
                    Button("Test north wall 220 hertz") { NativeAudio.shared.playTone(freq: 220, seconds: 0.8, gain: 0.3, pan: 0) }
                    Button("Test south wall 147 hertz") { NativeAudio.shared.playTone(freq: 146.83, seconds: 0.8, gain: 0.3, pan: 0) }
                    Button("Test west wall 440 hertz left") { NativeAudio.shared.playTone(freq: 440, seconds: 0.8, gain: 0.3, pan: -0.85) }
                    Button("Test east wall 880 hertz right") { NativeAudio.shared.playTone(freq: 880, seconds: 0.8, gain: 0.3, pan: 0.85) }
                    HStack {
                        Text("Footsteps volume")
                        Slider(value: $footstepVolume, in: 0...1)
                            .onChange(of: footstepVolume) { value in
                                NativeAudio.shared.footstepVolume = Float(value)
                            }
                    }
                    Button("Test footsteps") {
                        NativeAudio.shared.footstep(surface: "carpet")
                        NativeAudio.shared.footstep(surface: "metal plate")
                    }
                }
                Section("CC0 music, no ducking") {
                    HStack {
                        Text("Music volume")
                        Slider(value: $musicVolume, in: 0...1)
                            .onChange(of: musicVolume) { value in
                                NativeAudio.shared.musicVolume = Float(value)
                            }
                    }
                    Toggle("Mute music", isOn: $musicMuted)
                        .onChange(of: musicMuted) { value in
                            NativeAudio.shared.musicMuted = value
                        }
                    Text(NativeAudio.shared.musicStatus)
                    Text("CC0 music and sounds, licence log in app files. Music keeps playing through disc loading, doors and cutscenes — no ducking, no stopping; adjust volumes here.")
                        .font(.footnote)
                }
                Section("PS1-style disc loading") {
                    Toggle("Disc loading sounds", isOn: $discOn)
                        .onChange(of: discOn) { value in NativeAudio.shared.discSoundsOn = value }
                    HStack {
                        Text("Disc volume")
                        Slider(value: $discVolume, in: 0...1)
                            .onChange(of: discVolume) { value in
                                NativeAudio.shared.discVolume = Float(value)
                            }
                    }
                    Button("Test LifeRocks Ltd logo") {
                        NativeAudio.shared.logo(.lifeRocks)
                        VoiceStudio.shared.speak("LifeRocks Ltd. Life rocks.", character: "Parallel Charlie")
                    }
                    Button("Test MuseAI cooperation logo") {
                        NativeAudio.shared.logo(.museAI)
                        VoiceStudio.shared.speak("In cooperation with MuseAI.", character: "Parallel Charlie")
                    }
                    Button("Test boot logo chime") { NativeAudio.shared.disc(.bootLogo) }
                    Button("Test disc boot") { NativeAudio.shared.disc(.boot) }
                    Button("Test disc loading") { NativeAudio.shared.disc(.loading) }
                    Button("Test major door seek") { NativeAudio.shared.disc(.majorDoor) }
                    Button("Test cutscene transition") { NativeAudio.shared.disc(.cutscene) }
                    Button("Test menu return") { NativeAudio.shared.disc(.menuReturn) }
                    Text("Music keeps playing underneath whilst the disc loads. Original generated tray, spin-up, laser seek and read sounds — no Sony sounds. Import your own disc_boot.wav, disc_loading.wav, disc_door.wav, disc_cutscene.wav, disc_menu.wav, disc_bootlogo.wav, logo_liferocks.wav or logo_museai.wav in Import files to override.")
                        .font(.footnote)
                }
                Section("Haptics") {
                    Text(DualSenseHaptics.controllerDescription)
                    Button("Test DualSense hug") { Haptics.play("hug") }
                    Button("Test car speedbumps") {
                        for i in 0..<7 {
                            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.45) {
                                Haptics.play("bump-road")
                                NativeAudio.shared.earcon("bump-road")
                            }
                        }
                    }
                }
                Section("Fallback") {
                    Button("Open HTML fallback game") { showingHTML = true }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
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
                }
                Section("Imported files") {
                    if imports.imported.isEmpty {
                        Text("Nothing imported yet.")
                    } else {
                        ForEach(imports.imported, id: \.self) { line in Text(line) }
                    }
                    Button("Delete all imported files", role: .destructive) {
                        imports.deleteAllImports()
                    }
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
