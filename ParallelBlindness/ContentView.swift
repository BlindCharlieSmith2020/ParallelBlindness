import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Native Parallel Blindness: full Swift game like Joyomon.
/// HTML build remains only as a fallback in Settings.
///
/// Input repair: no accessibility container wraps the boot screen or
/// movement pad (a labelled container swallowed VoiceOver focus, so
/// touch double-taps did nothing), hardware keyboard commands are
/// captured explicitly, and DualSense/extended/micro controllers are
/// polled by ControllerInput. Every input path gives immediate
/// spoken, sound and haptic feedback, and every loading change is
/// announced with disc sound first — no silent waits.
struct ContentView: View {
    @StateObject private var game = NativeGame()
    @StateObject private var imports = ImportManager()
    @StateObject private var controller = ControllerInput()
    @ObservedObject private var loader = DiscLoader.shared
    @State private var suppressNextSheetReturn = false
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
    @State private var bootInProgress = false
    @State private var bootToken = 0
    @State private var inputStatus = "Input ready. Touch, keyboard and controller listening."
    @State private var loadingText = ""
    @State private var inputStarted = false
    /// Joyomon hold-to-walk: direction held by finger, button or
    /// surface swipe; one stride every 0.46 seconds until release,
    /// bump, door load, battle or sheet.
    @State private var walkDirection: Direction?
    @StateObject private var walkTicker = WalkTicker()
    @State private var lastStepAt = Date.distantPast
    @AccessibilityFocusState private var accessibilityFocus: String?

    private var sheetOpen: Bool {
        showingMenu || showingVoices || showingChapters || showingSettings
            || showingImports || showingHTML || showingChat
    }

    var body: some View {
        Group {
            if !booted {
                bootView
            } else {
                mainView
            }
        }
        .background(
            KeyboardCaptureView(enabled: !sheetOpen) { handleKey($0) }
                .frame(width: 1, height: 1)
                .accessibilityHidden(true)
        )
        .onAppear { startInput() }
        .onChange(of: sheetOpen) { open in if open { stopWalk(reason: "Sheet open.") } }
        .onChange(of: loader.isLoading) { loading in if loading { stopWalk(reason: "Disc loading.") } }
        .onChange(of: game.battle != nil) { inBattle in if inBattle { stopWalk(reason: "Battle.") } }
        .onReceive(walkTicker.$tick) { _ in
            guard let direction = walkDirection else { return }
            guard started, game.battle == nil, !sheetOpen, !loader.isLoading else {
                stopWalk(reason: "Stopped.")
                return
            }
            if !performMove(direction, source: "Walking") {
                stopWalk(reason: "Stopped.")
            }
        }
        .onReceive(controller.$event) { event in
            if let event { handleController(event) }
        }
    }

    // MARK: - Main screen

    private var mainView: some View {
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
                    if loader.isLoading || !loadingText.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(loader.isLoading ? loader.text : loadingText)
                        }
                        .accessibilityLabel("Loading. \(loader.isLoading ? loader.text : loadingText)")
                    }
                    Text(inputStatus)
                        .font(.footnote)
                        .accessibilityLabel("Input. \(inputStatus)")
                    Text(controller.status)
                        .font(.footnote)

                    if !started {
                        Button("Play with voices") { playWithVoices(source: "Touch") }
                            .buttonStyle(.borderedProminent)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .accessibilityFocused($accessibilityFocus, equals: "play")
                            .accessibilityHint("Starts the native game with character voices, music, sonar and footsteps. Keyboard P, DualSense Cross.")
                        Button("Voice selections") { openVoices(source: "Touch") }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .accessibilityFocused($accessibilityFocus, equals: "voices")
                            .accessibilityHint("Choose a character, then choose from every installed voice. Keyboard V, DualSense Triangle.")
                        Button("New game chapter one") { newGame(source: "Touch") }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .accessibilityHint("Keyboard N, DualSense Square.")
                    }

                    if let battle = game.battle {
                        battleView(battle)
                    } else {
                        if started {
                            WalkSurfaceView(
                                onSwipe: { dir in startWalk(dir, source: "Swipe") },
                                onSwipeEnded: { stopWalk(reason: "Finger lifted.") },
                                onDoubleTap: { performInteract(source: "Double tap") },
                                onSingleTap: { game.whereAmI(); inputStatus = game.status },
                                onTwoFingerSwipe: { left in performTurn(left: left, source: "Two-finger swipe") }
                            )
                            .frame(height: 170)
                            Text("Game area: swipe and keep your finger down to keep walking, lift to stop. Double tap interacts, single tap says where you are, two-finger swipe turns. Or hold a movement button below.")
                                .font(.footnote)
                        }
                        movementPad
                        actionRow
                    }

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                        Button("Menu") { openMenu(source: "Touch") }
                        Button("Chapters") { openChapters(source: "Touch") }
                        Button("Voices") { openVoices(source: "Touch") }
                        Button("Settings — voices, sonar, music, haptics") { openSettings(source: "Touch") }
                            .accessibilityHint("Opens settings with per-character voice selections, sonar, music and haptics. Keyboard G, DualSense Options.")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    Text("Walking is Joyomon-style: swipe on the game area and keep your finger down, or press and hold a movement button, to keep walking at a realistic stride; lift or release to stop. Ordinary steps are quiet — footsteps, sonar and beacons carry them. Keyboard: arrows or W A S D move, Q and E turn, Enter or F interact, V voices, M menu, C chapters, G settings, H encourage, X examine, L listen, R scan, Escape stops speech. DualSense: D-pad or left stick moves, right stick turns, Cross interacts, Circle back, Square encourage, Triangle voices, L1 and R1 turn, L2 listen, R2 scan, Create menu, Options settings.")
                        .font(.footnote)
                    Text(NativeAudio.shared.musicStatus)
                        .font(.footnote)
                    Text("CC0 music and sounds, licence log in app files. Every load is as slow as a PS1 by default — disc sounds, spoken progress, music playing underneath, no ducking. Loading pace (Authentic PS1, Fast, Instant) is in Settings.")
                        .font(.footnote)
                }
                .padding()
            }
            .navigationTitle("Parallel Blindness")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Stop speech") { stopSpeech(source: "Touch") }
                    Button("Test voice") {
                        feedback("Testing Parallel Charlie voice.")
                        VoiceStudio.shared.test("Parallel Charlie")
                    }
                    Button("Import files") { openImports(source: "Touch") }
                }
            }
            .sheet(isPresented: $showingMenu, onDismiss: { sheetReturned("Menu") }) { MenuView(game: game) }
            .sheet(isPresented: $showingChat, onDismiss: { sheetReturned("Chat") }) {
                NavigationStack {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Chat with Parallel Charlie").font(.headline)
                        Text("Nearby: " + game.rosterHere().map { "\($0.npc.name) (\($0.npc.mood))" }.joined(separator: ", "))
                            .font(.footnote)
                        ForEach(game.chatLog, id: \.self) { line in Text(line) }
                        TextField("Ask about encouragement, portal, eeffoc, voices…", text: $chatTopic)
                            .textFieldStyle(.roundedBorder)
                        Button("Send") {
                            feedback("Sending chat message.")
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
            .sheet(isPresented: $showingVoices, onDismiss: { sheetReturned("Voice selections") }) { VoiceStudioView() }
            .sheet(isPresented: $showingChapters, onDismiss: { sheetReturned("Chapters") }) { ChaptersView(game: game, started: $started, suppressReturn: $suppressNextSheetReturn) }
            .sheet(isPresented: $showingSettings, onDismiss: { sheetReturned("Settings") }) {
                SettingsView(game: game, showingHTML: $showingHTML)
            }
            .sheet(isPresented: $showingImports, onDismiss: { sheetReturned("Import files") }) { ImportView(imports: imports) }
            .sheet(isPresented: $showingHTML, onDismiss: { sheetReturned("HTML fallback") }) {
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
        }
    }

    // MARK: - Boot screen

    /// First screen: original disc-console boot homage. Buttons are
    /// individual accessibility elements — never wrap this screen in
    /// a labelled accessibility container.
    private var bootView: some View {
        ScrollView {
            VStack(spacing: 20) {
                Spacer(minLength: 24)
                if bootLogoStage == 1 {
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
                    Text("Logo: two overlapping portal rings, one purple and blue, one orange and pink, with two Charlies side by side.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                }
                Text(bootStage)
                    .multilineTextAlignment(.center)
                    .accessibilityLabel("Boot status. \(bootStage)")
                if bootInProgress || loader.isLoading || !loadingText.isEmpty {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(loader.isLoading ? loader.text : (loadingText.isEmpty ? bootStage : loadingText))
                    }
                    .accessibilityLabel("Loading. \(loader.isLoading ? loader.text : (loadingText.isEmpty ? bootStage : loadingText))")
                }
                Text(inputStatus)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .accessibilityLabel("Input. \(inputStatus)")
                Text(controller.status)
                    .font(.footnote)
                    .multilineTextAlignment(.center)

                Button(bootInProgress ? "Booting — please wait, or Skip boot" : "Insert disc and boot") {
                    bootDisc(source: "Touch")
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity, minHeight: 58)
                .disabled(bootInProgress)
                .accessibilityFocused($accessibilityFocus, equals: "insert")
                .accessibilityHint("Plays LifeRocks Ltd, in cooperation with MuseAI, then the disc boot, music underneath, then the main menu. Keyboard Enter, DualSense Cross.")

                Button("Voice selections") { openVoices(source: "Touch") }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .accessibilityFocused($accessibilityFocus, equals: "voices")
                    .accessibilityHint("Skip straight to choosing character voices. Keyboard V, DualSense Triangle.")

                Button("Skip boot") { skipBoot(source: "Touch") }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .accessibilityHint("Go straight to the main menu. Keyboard Escape, DualSense Circle.")
                Spacer(minLength: 24)
            }
            .padding()
        }
    }

    private func bootDisc(source: String) {
        guard !bootInProgress else {
            feedback("\(source) received. Already booting. \(bootStage) Skip boot is ready.")
            return
        }
        if loader.rejectIfLoading(source: source) { return }
        bootInProgress = true
        bootToken += 1
        let token = bootToken
        // Authentic PS1 boot by default: logos and disc boot take
        // their proper time (about 15 seconds all up), disc sounds
        // and spoken progress throughout, music underneath, no
        // ducking. Fast is quarter time, Instant near-immediate —
        // Settings, Loading pace. Skip boot still escapes anytime.
        let scale = NativeAudio.shared.loadingPace.scale
        let unit = scale == 0 ? 0.12 : 2.8 * scale
        NativeAudio.shared.start()
        NativeAudio.shared.playMusic(theme: "home")
        NativeAudio.shared.disc(.boot, span: unit * 3)
        setLoading("Loading, 0 percent. Inserting disc. Tray closing, disc spinning up. Music playing underneath.", percent: 0)

        func stage(_ delay: Double, _ body: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard token == bootToken, !booted else { return }
                body()
            }
        }
        stage(unit * 0.5) {
            setLoading("Loading, 12 percent. Laser seeking. LifeRocks Ltd logo next.", percent: 12)
        }
        stage(unit) {
            bootLogoStage = 1
            bootStage = "LifeRocks Ltd. Life rocks."
            setLoading("Loading, 25 percent. LifeRocks Ltd.", percent: 25)
            NativeAudio.shared.logo(.lifeRocks)
        }
        stage(unit * 1.5) {
            setLoading("Loading, 37 percent. Reading the disc.", percent: 37)
            NativeAudio.shared.keepMusicPlaying()
        }
        stage(unit * 2) {
            bootLogoStage = 2
            bootStage = "In cooperation with MuseAI."
            setLoading("Loading, 50 percent. In cooperation with MuseAI.", percent: 50)
            NativeAudio.shared.logo(.museAI)
        }
        stage(unit * 2.5) {
            setLoading("Loading, 62 percent. Laser seeking again.", percent: 62)
            NativeAudio.shared.keepMusicPlaying()
        }
        stage(unit * 3) {
            bootLogoStage = 3
            bootStage = "Tray closing. Disc spinning up. Laser seeking."
            setLoading("Loading, 75 percent. Parallel Blindness disc spinning up, laser seeking.", percent: 75)
            NativeAudio.shared.disc(.bootLogo, span: scale == 0 ? 0.3 : 6.0 * scale)
        }
        stage(unit * 3 + (scale == 0 ? 0.15 : 3.0 * scale)) {
            setLoading("Loading, 87 percent. Reading the disc, nearly there.", percent: 87)
            NativeAudio.shared.keepMusicPlaying()
        }
        stage(unit * 3 + (scale == 0 ? 0.3 : 6.0 * scale)) {
            bootStage = "Parallel Blindness. Main menu loaded."
            setLoading("Loaded, 100 percent. Main menu. Play with voices, voice selections, or new game chapter one.", percent: 100)
        }
        stage(unit * 3 + (scale == 0 ? 0.45 : 6.9 * scale)) {
            booted = true
            bootInProgress = false
            loadingText = ""
            inputStatus = "Main menu ready. Play with voices, Voice selections, or New game chapter one."
            focusSoon("play")
        }
    }

    private func skipBoot(source: String) {
        bootToken += 1
        bootInProgress = false
        DiscLoader.shared.cancel()
        NativeAudio.shared.disc(.menuReturn, span: 0.6)
        NativeAudio.shared.playMusic(theme: "home")
        booted = true
        loadingText = ""
        feedback("\(source) received. Boot skipped. Main menu loaded. Play with voices, voice selections, or new game chapter one.")
        focusSoon("play")
    }

    // MARK: - Feedback and loading

    private func feedback(_ text: String, speak: Bool = true) {
        inputStatus = text
        NativeAudio.shared.earcon("object")
        Haptics.play("select")
        if speak {
            VoiceStudio.shared.speak(text, character: "Parallel Charlie", interrupt: true)
        }
    }

    private func setLoading(_ text: String, percent: Int) {
        loadingText = text
        inputStatus = text
        Haptics.play("button")
        VoiceStudio.shared.speak(text, character: "Parallel Charlie", interrupt: true)
        if percent >= 100 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if loadingText == text { loadingText = "" }
            }
        }
    }

    private func focusSoon(_ id: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            accessibilityFocus = id
        }
    }

    private func startInput() {
        controller.start()
        DualSenseHaptics.start()
        NativeAudio.shared.start()
        NativeAudio.shared.preload()
        VoiceStudio.shared.preloadVoices()
        game.preloadChapter(game.chapterNumber)
        imports.refresh()
        guard !inputStarted else { return }
        inputStarted = true
        focusSoon(booted ? "play" : "insert")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if !booted && !bootInProgress {
                feedback("Parallel Blindness boot screen loaded. Insert disc and boot, Voice selections, or Skip boot. Keyboard Enter boots, V chooses voices. DualSense Cross boots, Triangle chooses voices.")
            }
        }
    }

    private func sheetReturned(_ name: String) {
        if suppressNextSheetReturn {
            suppressNextSheetReturn = false
            return
        }
        // Returning is a load too — as slow as a PS1, disc seeking,
        // spoken progress, music underneath.
        loader.run(moment: .menuReturn,
                   label: "Loading back from \(name).") { [self] in
            loadingText = ""
            inputStatus = "\(name) closed. \(started ? game.status : "Main menu ready.")"
            VoiceStudio.shared.speak(inputStatus, character: "Parallel Charlie", interrupt: true)
            focusSoon(started ? "play" : "voices")
        }
    }

    private func closeSheets(source: String) {
        showingMenu = false
        showingVoices = false
        showingChapters = false
        showingSettings = false
        showingImports = false
        showingHTML = false
        showingChat = false
        feedback("\(source) received. Closing sheet. Back to Parallel Blindness.")
    }

    // MARK: - Actions shared by touch, keyboard and controller

    private func playWithVoices(source: String) {
        guard !started else {
            feedback("\(source) received. Game already started. \(game.status)")
            return
        }
        if loader.rejectIfLoading(source: source) { return }
        NativeAudio.shared.start()
        game.continueGame { [self] in
            started = true
            inputStatus = "Game loaded. \(game.status)"
            focusSoon("play")
        }
    }

    private func newGame(source: String) {
        if loader.rejectIfLoading(source: source) { return }
        game.startChapter(1) { [self] in
            started = true
            inputStatus = "New game loaded. \(game.status)"
        }
    }

    private func openVoices(source: String) {
        if loader.rejectIfLoading(source: source) { return }
        VoiceStudio.shared.preloadVoices()
        loader.run(moment: .loading,
                   label: "Loading voice selections. Choose a character, then a voice.",
                   authenticDuration: 3.0) { [self] in
            if !booted {
                bootToken += 1
                bootInProgress = false
                booted = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showingVoices = true }
            } else {
                showingVoices = true
            }
        }
    }

    private func openMenu(source: String) {
        if loader.rejectIfLoading(source: source) { return }
        loader.run(moment: .menuReturn,
                   label: "Loading menu. Party, bag, shop, quest and save slots.") { [self] in
            showingMenu = true
        }
    }

    private func openChapters(source: String) {
        if loader.rejectIfLoading(source: source) { return }
        loader.run(moment: .loading,
                   label: "Loading chapters. Chapter \(game.unlocked) unlocked.",
                   authenticDuration: 3.0) { [self] in
            showingChapters = true
        }
    }

    private func openSettings(source: String) {
        if loader.rejectIfLoading(source: source) { return }
        loader.run(moment: .menuReturn,
                   label: "Loading settings. Voices, sonar, music, disc loading and haptics.") { [self] in
            showingSettings = true
        }
    }

    private func openImports(source: String) {
        if loader.rejectIfLoading(source: source) { return }
        loader.run(moment: .loading,
                   label: "Loading import files.",
                   authenticDuration: 3.0) { [self] in
            imports.refresh(announce: true)
            showingImports = true
        }
    }

    private func openChat(source: String) {
        if loader.rejectIfLoading(source: source) { return }
        loader.run(moment: .menuReturn,
                   label: "Loading chat with Parallel Charlie.") { [self] in
            showingChat = true
        }
    }

    private func stopSpeech(source: String) {
        SpeechBridge.shared.stop()
        inputStatus = "\(source) received. Speech stopped. Input ready."
        NativeAudio.shared.earcon("object")
        Haptics.play("button")
    }

    @discardableResult
    private func performMove(_ direction: Direction, source: String) -> Bool {
        if loader.rejectIfLoading(source: source) { inputStatus = loader.text; return false }
        // Realistic stride: held keys/buttons cannot outrun the
        // 0.46-second Joyomon pace; a too-soon repeat still answers
        // with a soft tick instead of silence.
        let now = Date()
        if now.timeIntervalSince(lastStepAt) < 0.40 {
            NativeAudio.shared.playTone(freq: 520, seconds: 0.05, gain: 0.08)
            return true
        }
        lastStepAt = now
        inputStatus = "\(source) \(direction.rawValue). Moving."
        let moved = game.move(direction)
        inputStatus = game.status
        return moved
    }

    /// Start Joyomon hold-to-walk: first stride immediately, then
    /// one stride every 0.46 seconds while held. Stops on release,
    /// bump, door/disc load, battle or sheet.
    private func startWalk(_ direction: Direction, source: String) {
        guard started, game.battle == nil, !sheetOpen else {
            feedback("\(source) \(direction.rawValue) received. Press Play first.")
            return
        }
        if loader.rejectIfLoading(source: source) { inputStatus = loader.text; return }
        stopWalk(reason: "")
        walkDirection = direction
        inputStatus = "Walking \(direction.rawValue). Lift your finger to stop."
        if !performMove(direction, source: source) {
            stopWalk(reason: "Stopped.")
            return
        }
        walkTicker.start()
    }

    private func stopWalk(reason: String) {
        let wasWalking = walkDirection != nil
        walkTicker.stop()
        walkDirection = nil
        if wasWalking, !reason.isEmpty {
            inputStatus = "\(reason) \(game.status)"
        }
    }

    private func performTurn(left: Bool, source: String) {
        if loader.rejectIfLoading(source: source) { inputStatus = loader.text; return }
        inputStatus = "\(source) turn \(left ? "left" : "right")."
        game.turn(left: left)
        inputStatus = game.status
    }

    private func performInteract(source: String) {
        if loader.rejectIfLoading(source: source) { inputStatus = loader.text; return }
        inputStatus = "\(source) interact."
        Haptics.play("select")
        game.interact()
        inputStatus = game.status
    }

    // MARK: - Keyboard

    private func handleKey(_ raw: String) {
        let key = raw.lowercased()
        if loader.isLoading && !sheetOpen {
            if key == UIKeyCommand.inputEscape.lowercased() {
                stopSpeech(source: "Keyboard Escape")
            } else {
                _ = loader.rejectIfLoading(source: "Keyboard \(raw)")
                inputStatus = loader.text
            }
            return
        }
        if sheetOpen {
            if key == UIKeyCommand.inputEscape.lowercased() {
                closeSheets(source: "Keyboard Escape")
            }
            return
        }
        if !booted {
            switch key {
            case "\r", " ", "p":
                bootDisc(source: "Keyboard Enter")
            case "v":
                openVoices(source: "Keyboard V")
            case UIKeyCommand.inputEscape.lowercased(), "s":
                skipBoot(source: "Keyboard Escape")
            default:
                feedback("Keyboard \(raw) received. Enter boots, V chooses voices, Escape skips boot.")
            }
            return
        }
        if game.battle != nil {
            switch key {
            case "\r", " ", "f", "h": game.battleMove("Hug")
            case "e": game.battleMove("Eeffoc Splash")
            case "b": game.battleMove("Steady Breath")
            case "c": game.battleMove("Courage")
            case UIKeyCommand.inputEscape.lowercased(): game.battleMove("Flee")
            case "v": openVoices(source: "Keyboard V")
            default: feedback("Keyboard \(raw) received. Battle: Enter hug, E eeffoc splash, B steady breath, C courage, Escape flee.")
            }
            inputStatus = game.status
            return
        }
        switch key {
        case UIKeyCommand.inputUpArrow.lowercased(), "w":
            if started { performMove(.north, source: "Keyboard") } else { feedback("Keyboard north received. Press P to play, or V for voices.") }
        case UIKeyCommand.inputDownArrow.lowercased(), "s":
            if started { performMove(.south, source: "Keyboard") } else { feedback("Keyboard south received. Press P to play, or V for voices.") }
        case UIKeyCommand.inputLeftArrow.lowercased(), "a":
            if started { performMove(.west, source: "Keyboard") } else { feedback("Keyboard west received. Press P to play, or V for voices.") }
        case UIKeyCommand.inputRightArrow.lowercased(), "d":
            if started { performMove(.east, source: "Keyboard") } else { feedback("Keyboard east received. Press P to play, or V for voices.") }
        case "q":
            if started { performTurn(left: true, source: "Keyboard Q") } else { feedback("Keyboard Q received. Press P to play first.") }
        case "e":
            if started { performTurn(left: false, source: "Keyboard E") } else { feedback("Keyboard E received. Press P to play first.") }
        case "\r", " ", "f", "t":
            if started { performInteract(source: "Keyboard Enter") } else { playWithVoices(source: "Keyboard Enter") }
        case "p":
            playWithVoices(source: "Keyboard P")
        case "n":
            newGame(source: "Keyboard N")
        case "v":
            openVoices(source: "Keyboard V")
        case "m":
            openMenu(source: "Keyboard M")
        case "c":
            openChapters(source: "Keyboard C")
        case "g":
            openSettings(source: "Keyboard G")
        case "h":
            if started { feedback("Keyboard H received. Encouraging."); game.encourage(); inputStatus = game.status }
            else { feedback("Keyboard H received. Press P to play first.") }
        case "x", "i":
            if started { game.whereAmI(); inputStatus = game.status }
            else { feedback("Keyboard X received. Press P to play first.") }
        case "l":
            if started { game.listen(); inputStatus = game.status }
            else { feedback("Keyboard L received. Press P to play first.") }
        case "r":
            if started { _ = game.scan(); inputStatus = game.status }
            else { feedback("Keyboard R received. Press P to play first.") }
        case UIKeyCommand.inputEscape.lowercased():
            stopSpeech(source: "Keyboard Escape")
        default:
            feedback("Keyboard \(raw) received. Arrows or W A S D move, Enter interacts, V voices, M menu, G settings.")
        }
    }

    // MARK: - Controller

    private func handleController(_ event: ControllerEvent) {
        let source = "DualSense \(event.label)"
        switch event.action {
        case .connected, .disconnected:
            feedback(event.label)
            return
        default:
            break
        }
        if loader.isLoading {
            if event.action == .back && !sheetOpen {
                stopSpeech(source: source)
            } else {
                _ = loader.rejectIfLoading(source: source)
                inputStatus = loader.text
            }
            return
        }
        if sheetOpen {
            switch event.action {
            case .back, .voices, .menu, .settings, .chapters:
                closeSheets(source: source)
            default:
                feedback("\(source) received. A sheet is open. Circle closes it and returns to the game.")
            }
            return
        }
        if !booted {
            switch event.action {
            case .primary:
                bootDisc(source: source)
            case .back:
                skipBoot(source: source)
            case .voices:
                openVoices(source: source)
            case .menu:
                skipBoot(source: source)
                openMenu(source: source)
            case .settings:
                skipBoot(source: source)
                openSettings(source: source)
            case .chapters:
                skipBoot(source: source)
                openChapters(source: source)
            default:
                feedback("\(source) received. Cross boots, Triangle chooses voices, Circle skips boot.")
            }
            return
        }
        if game.battle != nil {
            switch event.action {
            case .primary: game.battleMove("Hug")
            case .square: game.battleMove("Eeffoc Splash")
            case .voices: game.battleMove("Courage")
            case .back: game.battleMove("Flee")
            case .turnLeft, .turnRight: game.battleMove("Steady Breath")
            default: feedback("\(source) received. Battle: Cross hug, Square eeffoc splash, Triangle courage, L1 or R1 steady breath, Circle flee.")
            }
            inputStatus = game.status
            return
        }
        if !started {
            switch event.action {
            case .primary: playWithVoices(source: source)
            case .voices: openVoices(source: source)
            case .square: newGame(source: source)
            case .menu: openMenu(source: source)
            case .settings: openSettings(source: source)
            case .chapters: openChapters(source: source)
            case .back: stopSpeech(source: source)
            default: feedback("\(source) received. Cross plays with voices, Triangle chooses voices, Square new game.")
            }
            return
        }
        switch event.action {
        case .north: performMove(.north, source: source)
        case .south: performMove(.south, source: source)
        case .east: performMove(.east, source: source)
        case .west: performMove(.west, source: source)
        case .turnLeft: performTurn(left: true, source: source)
        case .turnRight: performTurn(left: false, source: source)
        case .primary: performInteract(source: source)
        case .square, .encourage:
            feedback("\(source) received. Encouraging.")
            game.encourage()
            inputStatus = game.status
        case .voices: openVoices(source: source)
        case .menu: openMenu(source: source)
        case .settings: openSettings(source: source)
        case .chapters: openChapters(source: source)
        case .examine:
            game.examine()
            inputStatus = game.status
        case .listen:
            game.listen()
            inputStatus = game.status
        case .scan:
            _ = game.scan()
            inputStatus = game.status
        case .complete:
            game.completeChapter()
            inputStatus = game.status
        case .back:
            stopSpeech(source: source)
        case .connected, .disconnected:
            break
        }
    }

    // MARK: - Movement / actions / battle

    private var movementPad: some View {
        VStack(spacing: 10) {
            Text("Movement")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                walkButton(.north, label: "North")
                walkButton(.west, label: "West")
                Button("Interact") { performInteract(source: "Touch") }
                    .buttonStyle(.borderedProminent)
                walkButton(.east, label: "East")
                Button("Turn left") { performTurn(left: true, source: "Touch") }
                walkButton(.south, label: "South")
                Button("Turn right") { performTurn(left: false, source: "Touch") }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    /// Movement button that answers a VoiceOver double tap with one
    /// stride and a press-and-hold (or the Walk continuously rotor
    /// action) with Joyomon hold-to-walk until release/stop.
    private func walkButton(_ direction: Direction, label: String) -> some View {
        Text(label)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.secondary.opacity(walkDirection == direction ? 0.35 : 0.15))
            .cornerRadius(10)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if walkDirection != direction { startWalk(direction, source: "Hold \(label)") }
                    }
                    .onEnded { _ in stopWalk(reason: "Finger lifted.") }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityHint("Double tap for one step \(direction.rawValue). Press and hold, or use the Walk continuously action, to keep walking; release to stop.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { performMove(direction, source: "Touch \(label)") }
            .accessibilityAction(named: "Walk continuously \(direction.rawValue)") {
                startWalk(direction, source: "Walk continuously")
            }
            .accessibilityAction(named: "Stop walking") {
                stopWalk(reason: "Stopped.")
                feedback("Stopped walking. \(game.status)")
            }
    }

    private var actionRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Actions")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                Button("Where am I?") { game.whereAmI(); inputStatus = game.status }
                    .buttonStyle(.borderedProminent)
                    .accessibilityHint("Room, facing, surface, steps to each wall, what is ahead, nearest door, person and object. Keyboard X or I, DualSense L3, or single tap on the game area.")
                Button("Talk") { performInteract(source: "Touch") }
                Button("Encourage") {
                    feedback("Touch Encourage received.")
                    game.encourage()
                    inputStatus = game.status
                }
                Button("Chat") { openChat(source: "Touch") }
                Button("Examine") { game.whereAmI(); inputStatus = game.status }
                Button("Listen") { game.listen(); inputStatus = game.status }
                Button("Scan") { _ = game.scan(); inputStatus = game.status }
                Button("Complete chapter") { game.completeChapter(); inputStatus = game.status }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    private func battleView(_ battle: BattleState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Battle: \(battle.enemy), level \(battle.enemyLevel), HP \(battle.enemyHP) of \(battle.enemyMaxHP)")
                .font(.headline)
            Text(battle.log)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                Button("Hug") { game.battleMove("Hug"); inputStatus = game.status }
                Button("Eeffoc Splash") { game.battleMove("Eeffoc Splash"); inputStatus = game.status }
                Button("Steady Breath") { game.battleMove("Steady Breath"); inputStatus = game.status }
                Button("Courage") { game.battleMove("Courage"); inputStatus = game.status }
                Button("Flee") { game.battleMove("Flee"); inputStatus = game.status }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding()
        .background(Color.secondary.opacity(0.12))
        .cornerRadius(12)
    }
}

/// 0.46-second stride clock for hold-to-walk.
final class WalkTicker: ObservableObject {
    @Published var tick = 0
    private var timer: Timer?
    func start() {
        stop()
        timer = Timer.scheduledTimer(withTimeInterval: 0.46, repeats: true) { [weak self] _ in
            self?.tick += 1
        }
    }
    func stop() {
        timer?.invalidate()
        timer = nil
    }
}

// MARK: - Joyomon game surface (direct touch)

/// Direct-interaction game area like Joyomon's: VoiceOver lets
/// swipes and taps reach the game here. One-finger swipe starts
/// walking that way and keeps walking while the finger stays down;
/// lifting stops. Double tap interacts, single tap examines,
/// two-finger swipe turns in place. The movement buttons below
/// remain as the accessible fallback.
struct WalkSurfaceView: UIViewRepresentable {
    var onSwipe: (Direction) -> Void
    var onSwipeEnded: () -> Void
    var onDoubleTap: () -> Void
    var onSingleTap: () -> Void
    var onTwoFingerSwipe: (Bool) -> Void

    func makeUIView(context: Context) -> WalkSurfaceUIView {
        let view = WalkSurfaceUIView()
        view.onSwipe = onSwipe
        view.onSwipeEnded = onSwipeEnded
        view.onDoubleTap = onDoubleTap
        view.onSingleTap = onSingleTap
        view.onTwoFingerSwipe = onTwoFingerSwipe
        return view
    }

    func updateUIView(_ uiView: WalkSurfaceUIView, context: Context) {
        uiView.onSwipe = onSwipe
        uiView.onSwipeEnded = onSwipeEnded
        uiView.onDoubleTap = onDoubleTap
        uiView.onSingleTap = onSingleTap
        uiView.onTwoFingerSwipe = onTwoFingerSwipe
    }
}

final class WalkSurfaceUIView: UIView {
    var onSwipe: ((Direction) -> Void)?
    var onSwipeEnded: (() -> Void)?
    var onDoubleTap: (() -> Void)?
    var onSingleTap: (() -> Void)?
    var onTwoFingerSwipe: ((Bool) -> Void)?

    private var active: [UITouch: CGPoint] = [:]
    private var seqFingers = 0
    private var startCentroid = CGPoint.zero
    private var swiped = false
    private var seqStart: TimeInterval = 0
    private var pendingTap: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityLabel = "Game area"
        accessibilityHint = "Direct touch. Swipe and keep your finger down to keep walking, lift to stop. Double tap interacts, single tap says where you are, two-finger swipe turns."
        accessibilityTraits = [.allowsDirectInteraction]
        backgroundColor = UIColor.secondarySystemBackground
        layer.cornerRadius = 12
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func centroid() -> CGPoint {
        let pts = active.keys.map { $0.location(in: self) }
        guard !pts.isEmpty else { return .zero }
        return CGPoint(x: pts.map { $0.x }.reduce(0, +) / CGFloat(pts.count),
                       y: pts.map { $0.y }.reduce(0, +) / CGFloat(pts.count))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if active.isEmpty {
            seqFingers = 0
            swiped = false
            seqStart = event?.timestamp ?? ProcessInfo.processInfo.systemUptime
        }
        for t in touches { active[t] = t.location(in: self) }
        seqFingers = max(seqFingers, active.count)
        startCentroid = centroid()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !swiped, !active.isEmpty else { return }
        let c = centroid()
        let dx = c.x - startCentroid.x
        let dy = c.y - startCentroid.y
        guard max(abs(dx), abs(dy)) >= 28 else { return }
        swiped = true
        pendingTap?.invalidate()
        if seqFingers >= 2 {
            onTwoFingerSwipe?(dx < 0)
        } else {
            let dir: Direction = abs(dx) >= abs(dy)
                ? (dx > 0 ? .east : .west)
                : (dy > 0 ? .south : .north)
            onSwipe?(dir)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches, cancelled: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches, cancelled: true)
    }

    private func finish(_ touches: Set<UITouch>, cancelled: Bool) {
        for t in touches { active.removeValue(forKey: t) }
        guard active.isEmpty else { return }
        if swiped {
            if seqFingers < 2 { onSwipeEnded?() }
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        guard !cancelled, seqFingers == 1, now - seqStart < 0.6 else { return }
        if pendingTap != nil {
            pendingTap?.invalidate()
            pendingTap = nil
            onDoubleTap?()
        } else {
            pendingTap = Timer.scheduledTimer(withTimeInterval: 0.30, repeats: false) { [weak self] _ in
                self?.pendingTap = nil
                self?.onSingleTap?()
            }
        }
    }
}

// MARK: - Hardware keyboard capture

/// Explicit UIKeyCommand capture so plain arrows/WASD/letters work
/// without depending on SwiftUI focus. Disabled while a sheet (for
/// example Chat text entry or a voice picker) is open.
struct KeyboardCaptureView: UIViewRepresentable {
    var enabled: Bool
    var onKey: (String) -> Void

    func makeUIView(context: Context) -> KeyCaptureUIView {
        let view = KeyCaptureUIView()
        view.onKey = onKey
        view.isEnabledForKeys = enabled
        view.isAccessibilityElement = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: KeyCaptureUIView, context: Context) {
        uiView.onKey = onKey
        uiView.isEnabledForKeys = enabled
        DispatchQueue.main.async {
            if enabled {
                if uiView.window != nil && !uiView.isFirstResponder {
                    uiView.becomeFirstResponder()
                }
            } else if uiView.isFirstResponder {
                uiView.resignFirstResponder()
            }
        }
    }
}

final class KeyCaptureUIView: UIView {
    var onKey: ((String) -> Void)?
    var isEnabledForKeys = true

    override var canBecomeFirstResponder: Bool { isEnabledForKeys }

    override var keyCommands: [UIKeyCommand]? {
        let keys = [
            UIKeyCommand.inputUpArrow, UIKeyCommand.inputDownArrow,
            UIKeyCommand.inputLeftArrow, UIKeyCommand.inputRightArrow,
            UIKeyCommand.inputEscape,
            "w", "a", "s", "d", "q", "e", "f", "t", "p", "n", "v",
            "m", "c", "g", "h", "x", "i", "l", "r", "b", "\r", " ",
        ]
        return keys.map {
            UIKeyCommand(input: $0, modifierFlags: [], action: #selector(handleKeyCommand(_:)))
        }
    }

    @objc private func handleKeyCommand(_ sender: UIKeyCommand) {
        guard isEnabledForKeys, let input = sender.input else { return }
        onKey?(input)
    }
}

struct MenuView: View {
    @ObservedObject var game: NativeGame
    @ObservedObject private var loader = DiscLoader.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if loader.isLoading {
                    Section("Disc loading") {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(loader.text)
                        }
                        .accessibilityLabel("Loading. \(loader.text)")
                    }
                }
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
                            Button("Save") {
                                if loader.rejectIfLoading(source: "Save slot \(slot)") { return }
                                loader.run(moment: .menuReturn,
                                           label: "Saving to memory card slot \(slot). Do not remove the memory card.",
                                           authenticDuration: 3.0) {
                                    game.saveSlot(slot)
                                }
                            }
                            Button("Load") {
                                if loader.rejectIfLoading(source: "Load slot \(slot)") { return }
                                loader.run(moment: .loading,
                                           label: "Loading save slot \(slot) from the memory card.") {
                                    if let save = game.loadSlot(slot) {
                                        game.apply(save)
                                        game.announce("Slot \(slot). Chapter \(game.chapterNumber), \(game.room.name). Quest: \(game.questText).")
                                    } else {
                                        game.announce("Slot \(slot) is empty. Nothing loaded.")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Menu")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if loader.rejectIfLoading(source: "Done") { return }
                        dismiss()
                    }
                }
            }
        }
    }
}

struct VoiceStudioView: View {
    @ObservedObject private var studio = VoiceStudio.shared
    @ObservedObject private var loader = DiscLoader.shared
    @Environment(\.dismiss) private var dismiss
    @State private var status = "Loading voice selections."
    @State private var selectedCharacter: String? = nil
    @State private var showingCharacter = false

    private func openCharacter(_ character: String) {
        if loader.rejectIfLoading(source: character) { return }
        loader.run(moment: .menuReturn,
                   label: "Loading voice choices for \(character).") {
            selectedCharacter = character
            showingCharacter = true
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Choose a character") {
                    Text(status)
                        .accessibilityLabel("Voice selections status. \(status)")
                    Text(studio.cachedVoiceCount.map { "\($0) installed voices available, including ToBe Said and every other system-wide voice. Choose a character first; only that character's picker loads, so this screen stays fast." } ?? "Loading installed voices in the background. Choose a character; the picker will be ready there.")
                        .font(.footnote)
                    Button("Refresh installed voices") {
                        status = "Refreshing installed voices. Please wait."
                        VoiceStudio.shared.speak(status, character: "Parallel Charlie", interrupt: true)
                        studio.refreshVoices()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                            status = "Voices refreshed. \(studio.cachedVoiceCount ?? studio.availableVoices.count) installed voices. Choose a character."
                            VoiceStudio.shared.speak(status, character: "Parallel Charlie", interrupt: true)
                        }
                    }
                }
                Section("Main cast") {
                    ForEach(VoiceStudio.mainCharacters, id: \.self) { character in
                        Button {
                            openCharacter(character)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(character)
                                Text("Voice: \(studio.voiceName(for: character))")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityLabel("\(character). Current voice \(studio.voiceName(for: character)). Choose voice, pitch, rate, volume and test.")
                    }
                }
                Section("Encourageable friends") {
                    ForEach(NPCRoster.names, id: \.self) { character in
                        Button {
                            openCharacter(character)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(character)
                                Text("Voice: \(studio.voiceName(for: character))")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityLabel("\(character). Current voice \(studio.voiceName(for: character)). Choose voice, pitch, rate, volume and test.")
                    }
                }
            }
            .navigationDestination(isPresented: $showingCharacter) {
                if let selectedCharacter {
                    VoiceCharacterView(character: selectedCharacter)
                }
            }
            .navigationTitle("Voice selections")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                studio.preloadVoices()
                status = studio.cachedVoiceCount.map { "Voice selections loaded. \($0) installed voices. Choose a character, starting with Narrator, Charlie and Parallel Charlie." } ?? "Voice selections loading installed voices in the background. Choose a character, starting with Narrator, Charlie and Parallel Charlie."
                VoiceStudio.shared.speak(status, character: "Parallel Charlie", interrupt: true)
            }
        }
    }
}

struct VoiceCharacterView: View {
    let character: String
    @ObservedObject private var studio = VoiceStudio.shared
    @State private var importing = false
    @State private var status = ""
    @State private var importedFiles: [String] = []

    var body: some View {
        List {
            Section("Voice for \(character)") {
                Picker("Voice", selection: Binding(
                    get: { studio.settings[character]?.voiceID ?? "" },
                    set: { newValue in
                        studio.selectVoice(newValue, for: character)
                        status = "\(character) voice saved: \(studio.voiceName(for: character)). Testing now."
                    }
                )) {
                    Text("Default en-NZ").tag("")
                    ForEach(studio.availableVoices, id: \.identifier) { voice in
                        Text("\(voice.name), \(voice.language)").tag(voice.identifier)
                    }
                }
                .accessibilityHint("Every installed system voice, including ToBe Said. Selecting a voice saves it and speaks a test immediately.")
                Text(status.isEmpty ? "Current voice: \(studio.voiceName(for: character))." : status)
                    .font(.footnote)
                    .accessibilityLabel("Voice status. \(status.isEmpty ? "Current voice \(studio.voiceName(for: character))" : status)")
            }
            Section("Pitch, rate and volume") {
                HStack {
                    Text("Pitch")
                    Slider(value: Binding(
                        get: { studio.settings[character]?.pitch ?? 1 },
                        set: { studio.settings[character]?.pitch = $0; studio.save() }
                    ), in: 0.5...2.0) { editing in
                        if !editing {
                            status = "\(character) pitch saved. Testing."
                            studio.test(character)
                        }
                    }
                    Text("\(Int((studio.settings[character]?.pitch ?? 1) * 100))%")
                        .font(.footnote)
                }
                HStack {
                    Text("Rate")
                    Slider(value: Binding(
                        get: { studio.settings[character]?.rate ?? 1 },
                        set: { studio.settings[character]?.rate = $0; studio.save() }
                    ), in: 0.6...1.6) { editing in
                        if !editing {
                            status = "\(character) rate saved. Testing."
                            studio.test(character)
                        }
                    }
                    Text("\(Int((studio.settings[character]?.rate ?? 1) * 100))%")
                        .font(.footnote)
                }
                HStack {
                    Text("Volume")
                    Slider(value: Binding(
                        get: { studio.settings[character]?.volume ?? 1 },
                        set: { studio.settings[character]?.volume = $0; studio.save() }
                    ), in: 0...1) { editing in
                        if !editing {
                            status = "\(character) volume saved. Testing."
                            studio.test(character)
                        }
                    }
                    Text("\(Int((studio.settings[character]?.volume ?? 1) * 100))%")
                        .font(.footnote)
                }
            }
            Section("Test and import") {
                Button("Test \(character)") {
                    status = "Testing \(character) with \(studio.voiceName(for: character))."
                    studio.test(character)
                }
                Button("Import WAV voice for \(character)") {
                    status = "Opening file picker for \(character) voice WAV."
                    VoiceStudio.shared.speak(status, character: "Parallel Charlie", interrupt: true)
                    importing = true
                }
                Text("Imported WAVs: \(importedFiles.isEmpty ? "none" : importedFiles.joined(separator: ", ")). Your own created voices only; no cloning.")
                    .font(.footnote)
            }
        }
        .navigationTitle(character)
        .onAppear {
            importedFiles = studio.importedVoiceFiles(character)
            status = "\(character). Current voice \(studio.voiceName(for: character)). \(studio.cachedVoiceCount ?? studio.availableVoices.count) installed voices in the picker."
            VoiceStudio.shared.speak(status, character: "Parallel Charlie", interrupt: true)
        }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    status = studio.importVoiceWAV(character: character, from: url)
                    importedFiles = studio.importedVoiceFiles(character)
                } else {
                    status = "Error: no voice file was selected."
                }
            case .failure(let error):
                status = "Error picking voice file: \(error.localizedDescription)"
            }
            VoiceStudio.shared.speak(status, character: "Parallel Charlie", interrupt: true)
        }
    }
}

struct ChaptersView: View {
    @ObservedObject var game: NativeGame
    @Binding var started: Bool
    @Binding var suppressReturn: Bool
    @ObservedObject private var loader = DiscLoader.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if loader.isLoading {
                    Section("Disc loading") {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(loader.text)
                        }
                        .accessibilityLabel("Loading. \(loader.text)")
                    }
                }
                ForEach(ChapterCatalogue.all, id: \.number) { entry in
                    Button {
                        if loader.rejectIfLoading(source: "Chapter \(entry.number)") { return }
                        loader.run(moment: .loading,
                                   label: "Loading chapter \(entry.number), \(entry.title). Preparing rooms, voices and sonar.") {
                            started = true
                            suppressReturn = true
                            game.startChapter(entry.number, playLoading: false)
                            dismiss()
                        }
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
                    Button("Done") {
                        if loader.rejectIfLoading(source: "Done") { return }
                        dismiss()
                    }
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
    @State private var loadingPace = NativeAudio.shared.loadingPace
    @ObservedObject private var loader = DiscLoader.shared
    @State private var showingVoicesInSettings = false

    var body: some View {
        NavigationStack {
            List {
                Section("Voice selections") {
                    Button("Choose character voices") {
                        if loader.rejectIfLoading(source: "Voice selections") { return }
                        loader.run(moment: .loading,
                                   label: "Loading voice selections. Choose a character, then a voice.",
                                   authenticDuration: 3.0) {
                            showingVoicesInSettings = true
                        }
                    }
                    .accessibilityHint("Per character installed voice picker, pitch, rate, volume and test. Saved on device.")
                    .navigationDestination(isPresented: $showingVoicesInSettings) { VoiceStudioView() }
                    Text("14 main characters plus 60 encourageable NPCs. More than 53 voices to cast, Charlie.")
                        .font(.footnote)
                }
                Section("Speech and descriptions") {
                    Toggle("Auto-speak scenes", isOn: $game.autoSpeak)
                        .onChange(of: game.autoSpeak) { value in
                            VoiceStudio.shared.speak("Auto-speak scenes \(value ? "on" : "off").", character: "Parallel Charlie", interrupt: true)
                        }
                    Picker("Description intensity", selection: $game.descriptionIntensity) {
                        Text("Gentle").tag("Gentle")
                        Text("Vivid").tag("Vivid")
                        Text("Graphic").tag("Graphic")
                    }
                }
                Section("Navigation — Joyomon style") {
                    Picker("Step announcements", selection: $game.stepAnnouncements) {
                        Text("Quiet Joyomon").tag("Quiet Joyomon")
                        Text("Every step").tag("Every step")
                    }
                    .onChange(of: game.stepAnnouncements) { value in
                        VoiceStudio.shared.speak("Step announcements: \(value). \(value == "Quiet Joyomon" ? "Footsteps, sonar and beacons carry ordinary steps; speech for surface changes and things beside you." : "Every step is spoken, as before.")", character: "Parallel Charlie", interrupt: true)
                    }
                    Text("Swipe on the game area and keep your finger down to keep walking, or press and hold a movement button. One realistic stride every 0.46 seconds; lift to stop. Bumps, doors and battles stop the walk.")
                        .font(.footnote)
                    Toggle("Looped beacons", isOn: $game.beaconsOn)
                        .onChange(of: game.beaconsOn) { value in
                            VoiceStudio.shared.speak("Looped beacons \(value ? "on. People, doors, chests, healing, shops and objects sing from where they stand." : "off.")", character: "Parallel Charlie", interrupt: true)
                        }
                    HStack {
                        Text("Beacon volume")
                        Slider(value: $game.beaconVolume, in: 0...1)
                    }
                    Picker("Beacon range steps", selection: $game.beaconRange) {
                        Text("4").tag(4); Text("6").tag(6); Text("8").tag(8)
                        Text("10").tag(10); Text("12").tag(12); Text("16").tag(16)
                    }
                    Text("Learn sounds — hear each beacon by name. Pan follows east and west; loudness swells approaching and fades leaving. Import loop_npc.wav, loop_door.wav, loop_chest.wav, loop_healing.wav, loop_shop.wav or loop_object.wav in Import files to use your own.")
                        .font(.footnote)
                    Button("Learn person beacon") {
                        NativeAudio.shared.previewBeacon(kind: "loop_npc")
                        VoiceStudio.shared.speak("Person beacon. A soft murmur hum that pans towards the person.", character: "Parallel Charlie", interrupt: true)
                    }
                    Button("Learn door beacon") {
                        NativeAudio.shared.previewBeacon(kind: "loop_door")
                        VoiceStudio.shared.speak("Door beacon. A soft chime that pans towards the door or exit.", character: "Parallel Charlie", interrupt: true)
                    }
                    Button("Learn chest beacon") {
                        NativeAudio.shared.previewBeacon(kind: "loop_chest")
                        VoiceStudio.shared.speak("Chest and hidden treasure beacon. A sparkling shimmer.", character: "Parallel Charlie", interrupt: true)
                    }
                    Button("Learn healing beacon") {
                        NativeAudio.shared.previewBeacon(kind: "loop_healing")
                        VoiceStudio.shared.speak("Healing beacon. A warm bell with a slow breathing swell.", character: "Parallel Charlie", interrupt: true)
                    }
                    Button("Learn shop beacon") {
                        NativeAudio.shared.previewBeacon(kind: "loop_shop")
                        VoiceStudio.shared.speak("Shop beacon. A friendly shop bell from the counter.", character: "Parallel Charlie", interrupt: true)
                    }
                    Button("Learn object beacon") {
                        NativeAudio.shared.previewBeacon(kind: "loop_object")
                        VoiceStudio.shared.speak("Object beacon. A quiet tick hum from useful objects.", character: "Parallel Charlie", interrupt: true)
                    }
                }
                Section("Manamon sonar") {
                    Toggle("Cardinal wall sonar", isOn: $game.sonarOn)
                        .onChange(of: game.sonarOn) { value in
                            game.updateSonar()
                            VoiceStudio.shared.speak("Cardinal wall sonar \(value ? "on" : "off").", character: "Parallel Charlie", interrupt: true)
                        }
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
                    Picker("Loading pace", selection: $loadingPace) {
                        ForEach(LoadingPace.allCases, id: \.self) { pace in
                            Text(pace.rawValue).tag(pace)
                        }
                    }
                    .onChange(of: loadingPace) { pace in
                        NativeAudio.shared.loadingPace = pace
                        VoiceStudio.shared.speak("Loading pace: \(pace.rawValue). \(pace.spoken)", character: "Parallel Charlie", interrupt: true)
                        NativeAudio.shared.disc(.menuReturn)
                    }
                    .accessibilityHint("Authentic PS1 is the default: every load takes its proper disc time. Fast is quarter time. Instant skips the wait.")
                    Text("Authentic PS1 durations: boot about 15 seconds with LifeRocks Ltd and MuseAI logos, game and chapter loads 8 seconds, cutscenes and battles 5 and a half, major doors 5, ordinary doors 3, menus and returns 2 and a half. Disc seek and read sounds repeat across every load, progress is spoken, and music keeps playing underneath with no ducking.")
                        .font(.footnote)
                    Toggle("Disc loading sounds", isOn: $discOn)
                        .onChange(of: discOn) { value in
                            NativeAudio.shared.discSoundsOn = value
                            if value { NativeAudio.shared.disc(.menuReturn) }
                            VoiceStudio.shared.speak("Disc loading sounds \(value ? "on" : "off"). Spoken loading progress stays on.", character: "Parallel Charlie", interrupt: true)
                        }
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
                    Text("Music keeps playing underneath whilst the disc loads. Test buttons play at the chosen pace, so Authentic tests really take their time. Physically modelled tray, spindle motor, laser sled seeks and read chatter, varied on every load — no simple synth tones, no Sony sounds. Import your own disc_boot.wav, disc_loading.wav, disc_door.wav, disc_cutscene.wav, disc_menu.wav, disc_bootlogo.wav, logo_liferocks.wav or logo_museai.wav in Import files to override; imported sounds loop across the whole load.")
                        .font(.footnote)
                }
                Section("Input — touch, keyboard, DualSense") {
                    Text(DualSenseHaptics.controllerDescription)
                    Text("Touch buttons are individual VoiceOver elements. Keyboard: arrows or W A S D move, Q and E turn, Enter interacts, V voices, M menu, C chapters, G settings, Escape stops speech. DualSense: D-pad or left stick moves with repeat, right stick turns, Cross interacts, Circle back, Square encourage, Triangle voices, L1 and R1 turn, L2 listen, R2 scan, Create menu, Options settings, L3 examine, R3 complete chapter.")
                        .font(.footnote)
                    Button("Test input feedback") {
                        NativeAudio.shared.earcon("object")
                        Haptics.play("select")
                        VoiceStudio.shared.speak("Input feedback working. Touch, keyboard and DualSense ready. \(DualSenseHaptics.controllerDescription)", character: "Parallel Charlie", interrupt: true)
                    }
                }
                Section("Haptics") {
                    Text(DualSenseHaptics.controllerDescription)
                    Button("Test DualSense hug") {
                        Haptics.play("hug")
                        VoiceStudio.shared.speak("DualSense hug test.", character: "Parallel Charlie", interrupt: true)
                    }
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
                    Button("Open HTML fallback game") {
                        if loader.rejectIfLoading(source: "HTML fallback") { return }
                        loader.run(moment: .loading,
                                   label: "Loading HTML fallback game.",
                                   authenticDuration: 4.0) {
                            showingHTML = true
                        }
                    }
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
            .onAppear {
                VoiceStudio.shared.speak("Import files loaded. \(imports.imported.count) imported files found. Choose an import slot.", character: "Parallel Charlie", interrupt: true)
            }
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
