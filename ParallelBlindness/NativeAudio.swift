import AVFoundation
import Combine
import Foundation

/// How long every load takes. Charlie's rule: every load should be
/// as slow as a PS1 — Authentic is the default. Fast is quarter
/// time; Instant skips the wait but keeps spoken feedback.
enum LoadingPace: String, CaseIterable {
    case authentic = "Authentic PS1"
    case fast = "Fast"
    case instant = "Instant"
    var scale: Double {
        switch self {
        case .authentic: return 1.0
        case .fast: return 0.25
        case .instant: return 0.0
        }
    }
    var spoken: String {
        switch self {
        case .authentic: return "Authentic PS1 loading. Every load takes its proper disc time, with disc sounds, spoken progress and music playing underneath."
        case .fast: return "Fast loading. Quarter of the authentic disc time."
        case .instant: return "Instant loading. No waiting, spoken feedback only."
        }
    }
}

/// Central disc loader: every transition — boot, game, chapter,
/// save slot, every door, cutscene, battle, menu and sheet — goes
/// through here, so every load really lasts its PS1 duration.
/// Disc seek/read sounds repeat across the whole wait, progress is
/// spoken at each stage, music keeps playing underneath with no
/// ducking, and the completion (the actual transition) only runs
/// when the load finishes. Input during a load is rejected loudly
/// with the current percent, never silently swallowed.
final class DiscLoader: ObservableObject {
    static let shared = DiscLoader()
    @Published private(set) var isLoading = false
    @Published private(set) var text = ""
    @Published private(set) var percent = 0
    private var token = 0
    private init() {}

    /// True (and loudly spoken) when a load is already running.
    @discardableResult
    func rejectIfLoading(source: String) -> Bool {
        guard isLoading else { return false }
        let message = "\(source) received. Still loading, \(percent) percent. \(text) Music keeps playing; please wait for the disc."
        NativeAudio.shared.earcon("object")
        Haptics.play("button")
        VoiceStudio.shared.speak(message, character: "Parallel Charlie", interrupt: true)
        return true
    }

    func run(moment: NativeAudio.DiscMoment, label: String,
             authenticDuration: Double? = nil,
             completion: @escaping () -> Void) {
        if rejectIfLoading(source: label) { return }
        let audio = NativeAudio.shared
        let duration = (authenticDuration ?? audio.authenticDuration(moment)) * audio.loadingPace.scale
        token += 1
        let myToken = token
        // Music first and underneath the whole load — no ducking.
        audio.keepMusicPlaying()
        guard duration > 0.05 else {
            // Instant: no wait, but still spoken feedback + music.
            isLoading = false
            percent = 100
            text = "Loaded instantly. \(label)"
            VoiceStudio.shared.speak(text, character: "Parallel Charlie", interrupt: true)
            audio.keepMusicPlaying()
            DispatchQueue.main.async { completion() }
            return
        }
        isLoading = true
        percent = 0
        audio.disc(moment, span: duration)
        let stages: [(Double, String)] = duration >= 4
            ? [(0, "Disc spinning up"), (0.25, "Laser seeking across the disc"),
               (0.5, "Reading the disc"), (0.75, "Laser seeking again, nearly there")]
            : [(0, "Disc spinning up"), (0.5, "Laser seeking, reading the disc")]
        for (fraction, phrase) in stages {
            DispatchQueue.main.asyncAfter(deadline: .now() + duration * fraction) { [weak self] in
                guard let self, self.token == myToken, self.isLoading else { return }
                self.percent = Int(fraction * 100)
                self.text = "Loading, \(self.percent) percent. \(label) \(phrase). Music playing underneath."
                Haptics.play("button")
                audio.keepMusicPlaying()
                VoiceStudio.shared.speak(self.text, character: "Parallel Charlie", interrupt: true)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self, self.token == myToken else { return }
            self.percent = 100
            self.text = "Loaded, 100 percent. \(label)"
            Haptics.play("success")
            audio.keepMusicPlaying()
            VoiceStudio.shared.speak(self.text, character: "Parallel Charlie", interrupt: true)
            // Let the 100 percent announcement land before the
            // transition speaks its own content.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                guard let self, self.token == myToken else { return }
                self.isLoading = false
                self.text = ""
                completion()
            }
        }
    }

    func cancel() {
        token += 1
        isLoading = false
        text = ""
        percent = 0
        NativeAudio.shared.stopDiscLoading()
        NativeAudio.shared.keepMusicPlaying()
    }
}


/// Native audio engine: generated footsteps/earcons, continuous Manamon
/// cardinal wall sonar, land/water sonar, door beacons and CC0 music.
/// Charlie's imported sonar WAVs (Documents/sonar/wall_north.wav etc.)
/// override the generated tones. No proprietary sounds are bundled.
final class NativeAudio {
    static let shared = NativeAudio()

    private var engine: AVAudioEngine?
    /// Single format for every engine connection and scheduled buffer.
    /// Scheduling a mono 44.1 kHz buffer into a stereo engine graph raises
    /// `_outputFormat.channelCount == buffer.format.channelCount` in
    /// AVFAudio (uncatchable), notably inside LiveContainer.
    private var engineFormat: AVAudioFormat?
    private var started = false
    private var engineUnavailable = false
    private var fallbackLoopPlayers: [String: AVAudioPlayer] = [:]
    private var fallbackEffectPlayers: [AVAudioPlayer] = []
    private var sonarPlayers: [String: AVAudioPlayerNode] = [:]
    private var sonarGains: [String: AVAudioMixerNode] = [:]
    private var effectPlayers: [AVAudioPlayerNode] = []
    private var musicPlayer: AVAudioPlayer?
    /// Previous theme fading out during a crossfade, so music is
    /// continuous through disc loading, doors and cutscenes.
    private var fadingMusicPlayer: AVAudioPlayer?
    /// True only after an explicit stopMusic(); disc loading must
    /// never stop or duck the music, so it resumes anything else.
    private var musicStoppedExplicitly = false
    private var soundPlayers: [AVAudioPlayer] = []
    var soundVolume: Float = 0.8
    private var dataCache: [String: Data] = [:]
    private var bufferCache: [String: AVAudioPCMBuffer] = [:]
    private let cacheLock = NSLock()
    private var prewarmed = false

    private func cachedData(_ key: String, load: () -> Data?) -> Data? {
        cacheLock.lock()
        if let data = dataCache[key] { cacheLock.unlock(); return data }
        cacheLock.unlock()
        guard let data = load() else { return nil }
        cacheLock.lock(); dataCache[key] = data; cacheLock.unlock()
        return data
    }

    /// Decode music/sounds and synthesise disc buffers off the main
    /// thread while the boot screen is already interactive, so pressing
    /// Insert disc / Play never waits silently for first-use work.
    func preload() {
        guard !prewarmed else { return }
        prewarmed = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            _ = self.cachedData("music-home") { MusicData.data("home") }
            _ = self.cachedData("music-portal") { MusicData.data("portal") }
            for name in ["bell", "door-open", "latch-keys", "footstep-carpet", "footstep-wood", "footstep-wood-2", "metal-plate", "cloth-hug"] {
                _ = self.cachedData("sound-\(name)") { SoundData.data(name) }
            }
            // Disc/logo buffers in the current engine format.
            _ = self.discNoiseBuffer(seconds: 0.8, sweepFrom: 1400, sweepTo: 4600, tremolo: 11)
            _ = self.discNoiseBuffer(seconds: 0.6, sweepFrom: 800, sweepTo: 2800, tremolo: 0)
            _ = self.discNoiseBuffer(seconds: 1.7, sweepFrom: 450, sweepTo: 5600, tremolo: 8)
            _ = self.toneBuffer(freq: 523, seconds: 0.35, wobble: 0, noiseMix: 0.05)
            _ = self.toneBuffer(freq: 293.66, seconds: 1.1, wobble: 0, noiseMix: 0.05)
        }
    }

    /// Play a bundled CC0 sound by name (see CC0-SOUNDS-LICENCE-LOG.md).
    func playCC0(_ name: String, volume: Float = 1.0) {
        activateSession()
        guard let data = cachedData("sound-\(name)", load: { SoundData.data(name) }),
              let player = try? AVAudioPlayer(data: data) else { return }
        player.volume = soundVolume * volume
        player.prepareToPlay()
        player.play()
        soundPlayers.append(player)
        if soundPlayers.count > 12 { soundPlayers.removeFirst() }
    }
    private var currentMusic = ""
    var musicVolume: Float = 0.35 { didSet { musicPlayer?.volume = musicMuted ? 0 : musicVolume } }
    var musicMuted = false { didSet { musicPlayer?.volume = musicMuted ? 0 : musicVolume } }
    var sonarVolume: Float = 0.8
    /// PS1-style disc loading sounds: entirely original synthesis
    /// (tray, spin-up, laser seeks, read chatter). No Sony/PlayStation
    /// sounds, jingles or samples are used or bundled. Charlie can
    /// override any stage with his own files in Documents/disc/
    /// (disc_boot.wav, disc_loading.wav, disc_door.wav,
    /// disc_cutscene.wav, disc_menu.wav, disc_bootlogo.wav; wav/mp3/m4a/aiff).
    var discSoundsOn: Bool {
        get { UserDefaults.standard.object(forKey: "discSoundsOn") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "discSoundsOn") }
    }
    var discVolume: Float {
        get { Float(UserDefaults.standard.object(forKey: "discVolume") as? Double ?? 0.8) }
        set { UserDefaults.standard.set(Double(newValue), forKey: "discVolume") }
    }
    private var discPlayers: [AVAudioPlayer] = []
    private var discToken = 0
    /// Loading pace, persisted; Authentic PS1 by default.
    var loadingPace: LoadingPace {
        get { LoadingPace(rawValue: UserDefaults.standard.string(forKey: "discLoadingPace") ?? "") ?? .authentic }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "discLoadingPace") }
    }
    /// Authentic PS1 duration for each load moment, before pace
    /// scaling: a 2x CD drive reading a new area takes seconds,
    /// not milliseconds. Boot logo longest, chapter/game next,
    /// doors and cutscenes in between, menus shortest — but every
    /// load is a real disc load.
    func authenticDuration(_ moment: DiscMoment) -> Double {
        switch moment {
        case .bootLogo: return 6.0
        case .boot: return 5.0
        case .loading: return 8.0
        case .majorDoor: return 4.5
        case .cutscene: return 5.5
        case .menuReturn: return 2.5
        }
    }
    func loadDuration(_ moment: DiscMoment) -> Double {
        authenticDuration(moment) * loadingPace.scale
    }
    /// Stop any stretched disc sequence (Skip boot / cancelled load).
    func stopDiscLoading() {
        discToken += 1
        discPlayers.forEach { $0.stop() }
        discPlayers.removeAll()
    }
    var footstepVolume: Float = 0.9
    private var stepParity = false

    private init() {}

    /// Activate the shared session without ever touching an audio graph.
    /// Speech, music and CC0 sounds use AVAudioPlayer/AVSpeechSynthesizer
    /// and remain available even if AVAudioEngine cannot start (notably
    /// inside LiveContainer, where an engine with no connected graph
    /// raises an uncatchable AVFAudio exception).
    @discardableResult
    func activateSession() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            return true
        } catch {
            return false
        }
    }

    /// Lazily build and start the engine only after a complete graph is
    /// connected to a valid output node. Never call engine.start() on an
    /// empty graph: AVFAudio raises inputNode/outputNode nil as an ObjC
    /// exception, which Swift do/catch cannot recover from.
    func start() {
        if started || engineUnavailable { return }
        guard activateSession() else { engineUnavailable = true; return }
        let candidate = AVAudioEngine()
        let output = candidate.outputNode
        let outputFormat = output.outputFormat(forBus: 0)
        let mixerFormat = candidate.mainMixerNode.outputFormat(forBus: 0)
        let rate = mixerFormat.sampleRate > 0 ? mixerFormat.sampleRate : outputFormat.sampleRate
        let channels = mixerFormat.channelCount > 0 ? mixerFormat.channelCount : outputFormat.channelCount
        guard rate > 0, channels > 0,
              let graphFormat = AVAudioFormat(standardFormatWithSampleRate: rate,
                                              channels: min(channels, 2)) else {
            engineUnavailable = true
            return
        }
        // Anchor graph: silent player -> mixer -> main mixer -> output.
        // Accessing/connecting mainMixerNode before start guarantees both
        // sides of the graph exist when AVFAudio validates it.
        let anchorPlayer = AVAudioPlayerNode()
        let anchorMixer = AVAudioMixerNode()
        candidate.attach(anchorPlayer)
        candidate.attach(anchorMixer)
        candidate.connect(anchorPlayer, to: anchorMixer, format: graphFormat)
        candidate.connect(anchorMixer, to: candidate.mainMixerNode, format: graphFormat)
        _ = candidate.mainMixerNode // auto-connected to output; do not reconnect
        anchorMixer.outputVolume = 0
        candidate.prepare()
        do {
            try candidate.start()
            engine = candidate
            engineFormat = graphFormat
            started = true
        } catch {
            candidate.stop()
            engine = nil
            engineFormat = nil
            started = false
            engineUnavailable = true
        }
    }

    var audioStatus: String {
        if started { return "Native audio engine running." }
        if engineUnavailable { return "Audio engine unavailable; using fallback players for tones, sonar, music and voices." }
        return "Audio will start when first needed."
    }

    /// Encode a mono float buffer as WAV data for AVAudioPlayer fallback.
    private func wavData(from buffer: AVAudioPCMBuffer) -> Data? {
        guard let channels = buffer.floatChannelData else { return nil }
        let frames = Int(buffer.frameLength)
        let rate = Int(buffer.format.sampleRate)
        var data = Data()
        func append32(_ v: UInt32) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 4)) }
        func append16(_ v: UInt16) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 2)) }
        data.append(Data("RIFF".utf8)); append32(UInt32(36 + frames * 2)); data.append(Data("WAVEfmt ".utf8))
        append32(16); append16(1); append16(1); append32(UInt32(rate)); append32(UInt32(rate * 2)); append16(2); append16(16)
        data.append(Data("data".utf8)); append32(UInt32(frames * 2))
        for i in 0..<frames {
            let clamped = max(-1.0, min(1.0, channels[0][i]))
            append16(UInt16(bitPattern: Int16(clamped * 32767)))
        }
        return data
    }

    private func fallbackLoop(name: String, freq: Double, pan: Float, wobble: Double, gain: Float, seconds: Double) {
        activateSession()
        if fallbackLoopPlayers[name] == nil {
            let player: AVAudioPlayer?
            if let url = importedSonarURL(name) {
                player = try? AVAudioPlayer(contentsOf: url)
            } else if let buf = toneBuffer(freq: freq, seconds: seconds, wobble: wobble, noiseMix: name == "land" ? 0.9 : 0.25),
                      let data = wavData(from: buf) {
                player = try? AVAudioPlayer(data: data)
            } else { player = nil }
            guard let player else { return }
            player.numberOfLoops = -1
            player.pan = pan
            player.volume = gain
            player.prepareToPlay()
            player.play()
            fallbackLoopPlayers[name] = player
            return
        }
        fallbackLoopPlayers[name]?.pan = pan
        fallbackLoopPlayers[name]?.volume = gain
        if fallbackLoopPlayers[name]?.isPlaying != true { fallbackLoopPlayers[name]?.play() }
    }

    /// Format buffers must use: the engine graph format when running,
    /// otherwise mono 44.1 kHz for AVAudioPlayer WAV fallback.
    private var bufferFormat: AVAudioFormat {
        engineFormat ?? AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    }

    private func makeBuffer(seconds: Double, fill: (Int, Double) -> Float) -> AVAudioPCMBuffer? {
        let format = bufferFormat
        let rate = format.sampleRate
        let frames = AVAudioFrameCount(seconds * rate)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let data = buffer.floatChannelData else { return nil }
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            let sample = fill(i, Double(i) / rate)
            for channel in 0..<Int(format.channelCount) {
                data[channel][i] = sample
            }
        }
        return buffer
    }

    /// AVFAudio asserts (uncatchably) if a scheduled buffer's format does
    /// not match the player node's output format, so validate first and
    /// fall back to AVAudioPlayer instead of ever scheduling a mismatch.
    private func formatMatchesEngine(_ buffer: AVAudioPCMBuffer) -> Bool {
        guard let engineFormat else { return false }
        return buffer.format.sampleRate == engineFormat.sampleRate
            && buffer.format.channelCount == engineFormat.channelCount
            && buffer.format.commonFormat == engineFormat.commonFormat
            && buffer.format.isInterleaved == engineFormat.isInterleaved
    }

    /// Seamless loop buffer: duration is an exact integer number of
    /// cycles of both the tone and its AM wobble, so phase is continuous
    /// at the loop point with no gap, click or nanosecond hole. Noise is
    /// crossfaded end-to-start for the same reason.
    private func toneBuffer(freq: Double, seconds: Double, wobble: Double, noiseMix: Float) -> AVAudioPCMBuffer? {
        let format = bufferFormat
        let key = "tone-\(freq)-\(seconds)-\(wobble)-\(noiseMix)-\(format.sampleRate)-\(format.channelCount)"
        cacheLock.lock()
        if let cached = bufferCache[key] { cacheLock.unlock(); return cached }
        cacheLock.unlock()
        guard let buffer = makeToneBuffer(freq: freq, seconds: seconds, wobble: wobble, noiseMix: noiseMix) else { return nil }
        cacheLock.lock()
        if bufferCache.count > 96 { bufferCache.removeAll() }
        bufferCache[key] = buffer
        cacheLock.unlock()
        return buffer
    }

    private func makeToneBuffer(freq: Double, seconds: Double, wobble: Double, noiseMix: Float) -> AVAudioPCMBuffer? {
        let cycles = max(1.0, (freq * seconds).rounded())
        let loopSeconds = cycles / freq
        let wobbleCycles = wobble > 0 ? max(1.0, (wobble * loopSeconds).rounded()) : 0
        let effectiveWobble = wobble > 0 ? wobbleCycles / loopSeconds : 0
        var seed: UInt32 = UInt32(freq * 100) &+ 12345
        var noiseSamples: [Float] = []
        let frameCount = Int(loopSeconds * bufferFormat.sampleRate)
        for _ in 0..<frameCount {
            seed = seed &* 1664525 &+ 1013904223
            noiseSamples.append(Float(seed % 2000) / 1000.0 - 1.0)
        }
        let fade = min(2048, frameCount / 4)
        if fade > 0 {
            for i in 0..<fade {
                let mix = Float(i) / Float(fade)
                let tail = noiseSamples[frameCount - fade + i]
                noiseSamples[i] = noiseSamples[i] * mix + tail * (1 - mix)
            }
        }
        return makeBuffer(seconds: loopSeconds) { index, t in
            let noise = index < noiseSamples.count ? noiseSamples[index] : 0
            let am = 0.82 + 0.18 * sin(2 * Double.pi * effectiveWobble * t)
            let sine = sin(2 * Double.pi * freq * t)
            return Float(sine * am) * (1 - noiseMix) + noise * noiseMix * 0.35
        }
    }

    private func importedSonarURL(_ name: String) -> URL? {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = docs.appendingPathComponent("sonar").appendingPathComponent(name + ".wav")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Continuous cardinal sonar. distances: steps to wall per direction.
    func updateSonar(north: Int, east: Int, south: Int, west: Int,
                     surface: String, range: Int, enabled: Bool) {
        start()
        let specs: [(String, Double, Float, Double, Int)] = [
            ("wall_north", 220.0, 0.0, 5.6, north),
            ("wall_south", 146.83, 0.0, 3.8, south),
            ("wall_west", 440.0, -0.85, 9.0, west),
            ("wall_east", 880.0, 0.85, 9.1, east),
        ]
        for (name, freq, pan, wobble, dist) in specs {
            let gain: Float = (enabled && dist <= range)
                ? sonarVolume * 0.16 / pow(Float(max(1, dist)), 0.8) : 0
            if started { setLoop(name: name, freq: freq, pan: pan, wobble: wobble, gain: gain, seconds: 2.0) }
            else { fallbackLoop(name: name, freq: freq, pan: pan, wobble: wobble, gain: gain, seconds: 2.0) }
        }
        let landGain: Float = enabled && ["grass", "bark chips", "concrete"].contains(surface) ? sonarVolume * 0.05 : 0
        if started { setLoop(name: "land", freq: 10200, pan: 0, wobble: 2.0, gain: landGain, seconds: 1.0) }
        else { fallbackLoop(name: "land", freq: 10200, pan: 0, wobble: 2.0, gain: landGain, seconds: 1.0) }
        let waterGain: Float = enabled && surface == "water" ? sonarVolume * 0.09 : 0
        if started { setLoop(name: "water", freq: 1200, pan: 0, wobble: 3.0, gain: waterGain, seconds: 3.0) }
        else { fallbackLoop(name: "water", freq: 1200, pan: 0, wobble: 3.0, gain: waterGain, seconds: 3.0) }
    }

    private func setLoop(name: String, freq: Double, pan: Float, wobble: Double, gain: Float, seconds: Double) {
        // Charlie's imported sonar WAVs keep their own format via
        // AVAudioPlayer; never force them into the engine graph.
        if importedSonarURL(name) != nil {
            fallbackLoop(name: name, freq: freq, pan: pan, wobble: wobble, gain: gain, seconds: seconds)
            return
        }
        guard let engine, started, let engineFormat else { fallbackLoop(name: name, freq: freq, pan: pan, wobble: wobble, gain: gain, seconds: seconds); return }
        if sonarPlayers[name] == nil {
            let player = AVAudioPlayerNode()
            let mixer = AVAudioMixerNode()
            engine.attach(player)
            engine.attach(mixer)
            engine.connect(player, to: mixer, format: engineFormat)
            engine.connect(mixer, to: engine.mainMixerNode, format: engineFormat)
            player.pan = pan
            sonarPlayers[name] = player
            sonarGains[name] = mixer
            if let buf = toneBuffer(freq: freq, seconds: seconds, wobble: wobble, noiseMix: name == "land" ? 0.9 : 0.25),
               formatMatchesEngine(buf) {
                player.scheduleBuffer(buf, at: nil, options: [.loops], completionHandler: nil)
            } else {
                fallbackLoop(name: name, freq: freq, pan: pan, wobble: wobble, gain: gain, seconds: seconds)
            }
            player.play()
        }
        sonarGains[name]?.outputVolume = gain
    }

    func stopSonar() {
        for (_, mixer) in sonarGains { mixer.outputVolume = 0 }
        for (_, player) in fallbackLoopPlayers { player.volume = 0 }
    }

    func playTone(freq: Double, seconds: Double = 0.18, gain: Float = 0.25, pan: Float = 0, delay: Double = 0) {
        start()
        guard let buf = toneBuffer(freq: freq, seconds: seconds, wobble: 0, noiseMix: 0.05) else { return }
        playBuffer(buf, gain: gain, pan: pan, delay: delay)
    }

    /// Schedule a buffer through the engine when its format matches
    /// exactly, otherwise via AVAudioPlayer WAV fallback. Never
    /// schedules a mismatched format (uncatchable AVFAudio assertion).
    private func playBuffer(_ buf: AVAudioPCMBuffer, gain: Float, pan: Float, delay: Double) {
        start()
        guard started, let engine, let engineFormat, formatMatchesEngine(buf) else {
            activateSession()
            guard let data = wavData(from: buf), let fallback = try? AVAudioPlayer(data: data) else { return }
            fallback.volume = gain; fallback.pan = pan; fallback.prepareToPlay()
            fallbackEffectPlayers.append(fallback)
            if fallbackEffectPlayers.count > 24 { fallbackEffectPlayers.removeFirst().stop() }
            if delay > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { fallback.play() } }
            else { fallback.play() }
            return
        }
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: engineFormat)
        player.pan = pan
        player.volume = gain
        effectPlayers.append(player)
        if effectPlayers.count > 24 {
            let old = effectPlayers.removeFirst()
            old.stop()
            engine.detach(old)
        }
        player.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { player.play() }
        } else {
            player.play()
        }
    }

    // MARK: - PS1-style disc loading (original synthesis, no Sony sounds)

    enum DiscMoment { case bootLogo, boot, loading, majorDoor, cutscene, menuReturn
        var importName: String {
            switch self {
            case .bootLogo: return "disc_bootlogo"
            case .boot: return "disc_boot"
            case .loading: return "disc_loading"
            case .majorDoor: return "disc_door"
            case .cutscene: return "disc_cutscene"
            case .menuReturn: return "disc_menu"
            }
        }
    }

    private func importedDiscURL(_ name: String) -> URL? {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        for ext in ["wav", "mp3", "m4a", "aiff"] {
            let url = docs.appendingPathComponent("disc").appendingPathComponent(name + "." + ext)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    /// Filtered-noise burst: tray slides, spin whir, laser seeks.
    /// `sweep` slides a crude one-pole lowpass cutoff over the burst.
    private func discNoiseBuffer(seconds: Double, sweepFrom: Double, sweepTo: Double,
                                 tremolo: Double = 0) -> AVAudioPCMBuffer? {
        let format = bufferFormat
        let key = "discnoise-\(seconds)-\(sweepFrom)-\(sweepTo)-\(tremolo)-\(format.sampleRate)-\(format.channelCount)"
        cacheLock.lock()
        if let cached = bufferCache[key] { cacheLock.unlock(); return cached }
        cacheLock.unlock()
        var seed: UInt32 = UInt32(seconds * 100000) &+ 987654321
        var lp = 0.0
        guard let buf = makeBuffer(seconds: seconds, fill: { _, t in
            seed = seed &* 1664525 &+ 1013904223
            let white = Double(seed % 2000) / 1000.0 - 1.0
            let frac = seconds > 0 ? t / seconds : 1
            let cutoff = sweepFrom + (sweepTo - sweepFrom) * frac
            let alpha = min(1.0, cutoff / 22050.0)
            lp += alpha * (white - lp)
            let env = min(1.0, t / 0.03) * min(1.0, max(0.0, (seconds - t) / 0.05))
            let trem = tremolo > 0 ? 0.75 + 0.25 * sin(2 * Double.pi * tremolo * t) : 1.0
            return Float(lp * 2.2 * env * trem)
        }) else { return nil }
        cacheLock.lock()
        if bufferCache.count > 96 { bufferCache.removeAll() }
        bufferCache[key] = buf
        cacheLock.unlock()
        return buf
    }

    private func discNoise(seconds: Double, gain: Float, delay: Double,
                           sweepFrom: Double, sweepTo: Double, tremolo: Double = 0) {
        guard let buf = discNoiseBuffer(seconds: seconds, sweepFrom: sweepFrom,
                                        sweepTo: sweepTo, tremolo: tremolo) else { return }
        playBuffer(buf, gain: gain * discVolume, pan: 0, delay: delay)
    }

    /// Laser seek: a few short ticks stepping across the disc.
    private func discSeeks(count: Int, startDelay: Double, spacing: Double, gain: Float) {
        for i in 0..<count {
            let pan = count > 1 ? Float(i) / Float(count - 1) * 1.2 - 0.6 : 0
            playTone(freq: 2100 + Double(i % 3) * 350, seconds: 0.03,
                     gain: gain * discVolume, pan: pan, delay: startDelay + Double(i) * spacing)
            discNoise(seconds: 0.035, gain: gain * 0.7, delay: startDelay + Double(i) * spacing,
                      sweepFrom: 6000, sweepTo: 3000)
        }
    }

    /// Original PS1-style disc moment. Boot: tray closes, disc spins
    /// up, laser seeks, then a soft original two-note settle (not any
    /// console jingle). Loading/door/cutscene are shorter seeks with
    /// read chatter; menu return is a quick seek home.
    func disc(_ moment: DiscMoment, span: Double? = nil) {
        // Charlie's rule: music keeps playing whilst it's loading,
        // and every load is as slow as a PS1. Disc sounds layer
        // over the music at full music volume — no ducking, no
        // stopping — and seek/read bursts repeat across the whole
        // span so the disc is heard working until the load ends.
        activateSession()
        let duration = span ?? loadDuration(moment)
        discToken += 1
        let myToken = discToken
        guard discSoundsOn, discVolume > 0 else { keepMusicPlaying(); return }
        if let url = importedDiscURL(moment.importName),
           let player = try? AVAudioPlayer(contentsOf: url) {
            player.volume = discVolume
            if duration > 0.05, player.duration > 0.05 {
                player.numberOfLoops = max(0, Int(ceil(duration / player.duration)) - 1)
                DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
                    guard let self, self.discToken == myToken else { return }
                    player.stop()
                }
            }
            player.play()
            discPlayers.append(player)
            if discPlayers.count > 6 { discPlayers.removeFirst().stop() }
            keepMusicPlaying()
            return
        }
        switch moment {
        case .bootLogo:
            // Unique first-screen boot: tray, spin-up, seeks, then an
            // original portal-rings chime (D-F#-A-D shimmer). An homage
            // to disc-console boots only: no Sony logo, jingle or sample.
            discNoise(seconds: 0.6, gain: 0.20, delay: 0, sweepFrom: 800, sweepTo: 2800)
            playTone(freq: 120, seconds: 0.14, gain: 0.32 * discVolume, delay: 0.6)
            discNoise(seconds: 1.7, gain: 0.15, delay: 0.72, sweepFrom: 450, sweepTo: 5600, tremolo: 8)
            discSeeks(count: 6, startDelay: 1.35, spacing: 0.17, gain: 0.15)
            discNoise(seconds: 0.55, gain: 0.09, delay: 2.35, sweepFrom: 4400, sweepTo: 1700, tremolo: 23)
            for (i, freq) in [293.66, 369.99, 440.0, 587.33].enumerated() {
                playTone(freq: freq, seconds: 1.1, gain: 0.15 * discVolume, delay: 2.95 + Double(i) * 0.22)
                playTone(freq: freq * 2, seconds: 0.7, gain: 0.05 * discVolume, delay: 2.95 + Double(i) * 0.22)
            }
        case .boot:
            discNoise(seconds: 0.55, gain: 0.20, delay: 0, sweepFrom: 900, sweepTo: 2600) // tray slide
            playTone(freq: 140, seconds: 0.12, gain: 0.30 * discVolume, delay: 0.55)      // tray latch clunk
            discNoise(seconds: 1.5, gain: 0.16, delay: 0.65, sweepFrom: 500, sweepTo: 5200, tremolo: 9) // spin-up whir
            discSeeks(count: 5, startDelay: 1.15, spacing: 0.16, gain: 0.16)
            discNoise(seconds: 0.5, gain: 0.10, delay: 2.0, sweepFrom: 4200, sweepTo: 1800, tremolo: 22) // read chatter
            playTone(freq: 392, seconds: 0.5, gain: 0.16 * discVolume, delay: 2.55)       // original settle notes
            playTone(freq: 587, seconds: 0.8, gain: 0.14 * discVolume, delay: 2.85)
        case .loading:
            discNoise(seconds: 0.8, gain: 0.13, delay: 0, sweepFrom: 1400, sweepTo: 4600, tremolo: 11)
            discSeeks(count: 6, startDelay: 0.25, spacing: 0.14, gain: 0.15)
            discNoise(seconds: 0.45, gain: 0.09, delay: 1.05, sweepFrom: 3800, sweepTo: 1600, tremolo: 24)
            playTone(freq: 523, seconds: 0.35, gain: 0.13 * discVolume, delay: 1.55)
        case .majorDoor:
            discSeeks(count: 4, startDelay: 0, spacing: 0.15, gain: 0.15)
            discNoise(seconds: 0.7, gain: 0.11, delay: 0.15, sweepFrom: 1800, sweepTo: 4200, tremolo: 13)
            discNoise(seconds: 0.35, gain: 0.08, delay: 0.85, sweepFrom: 3400, sweepTo: 1500, tremolo: 24)
        case .cutscene:
            discNoise(seconds: 0.6, gain: 0.12, delay: 0, sweepFrom: 3200, sweepTo: 900, tremolo: 8) // spin settles
            discSeeks(count: 3, startDelay: 0.45, spacing: 0.18, gain: 0.14)
            discNoise(seconds: 0.55, gain: 0.10, delay: 0.95, sweepFrom: 1200, sweepTo: 4000, tremolo: 16)
            playTone(freq: 440, seconds: 0.45, gain: 0.13 * discVolume, delay: 1.55)
            playTone(freq: 659, seconds: 0.6, gain: 0.11 * discVolume, delay: 1.8)
        case .menuReturn:
            discSeeks(count: 3, startDelay: 0, spacing: 0.12, gain: 0.13)
            discNoise(seconds: 0.4, gain: 0.09, delay: 0.1, sweepFrom: 2600, sweepTo: 1400, tremolo: 18)
            playTone(freq: 494, seconds: 0.3, gain: 0.12 * discVolume, delay: 0.55)
        }
        // Stretch: repeated laser seeks and read chatter across the
        // whole authentic span, then a settle at the end, so a long
        // load never falls silent after the first seek.
        if duration > 2.2 {
            var offset = 1.7
            var cycle = 0
            while offset < duration - 0.8 {
                let at = offset
                let panCycle = cycle
                DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
                    guard let self, self.discToken == myToken,
                          self.discSoundsOn, self.discVolume > 0 else { return }
                    self.discSeeks(count: 4, startDelay: 0, spacing: 0.15, gain: 0.14)
                    self.discNoise(seconds: 0.7, gain: 0.10, delay: 0.2,
                                   sweepFrom: panCycle % 2 == 0 ? 1500 : 4200,
                                   sweepTo: panCycle % 2 == 0 ? 4400 : 1600, tremolo: 15)
                    self.discNoise(seconds: 0.4, gain: 0.08, delay: 0.95,
                                   sweepFrom: 3800, sweepTo: 1700, tremolo: 23)
                    self.keepMusicPlaying()
                }
                offset += 1.7
                cycle += 1
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.1, duration - 0.55)) { [weak self] in
                guard let self, self.discToken == myToken,
                      self.discSoundsOn, self.discVolume > 0 else { return }
                if moment == .bootLogo {
                    for (i, freq) in [293.66, 369.99, 440.0, 587.33].enumerated() {
                        self.playTone(freq: freq, seconds: 1.0, gain: 0.15 * self.discVolume,
                                      delay: Double(i) * 0.18)
                    }
                } else {
                    self.playTone(freq: 523, seconds: 0.35, gain: 0.13 * self.discVolume)
                    self.playTone(freq: 784, seconds: 0.5, gain: 0.11 * self.discVolume, delay: 0.22)
                }
                self.keepMusicPlaying()
            }
        }
        // Disc is already sounding; now guarantee music underneath it.
        keepMusicPlaying()
    }

    // MARK: - Boot logos (original, spoken in ContentView)

    enum LogoMoment { case lifeRocks, museAI
        var importName: String {
            switch self {
            case .lifeRocks: return "logo_liferocks"
            case .museAI: return "logo_museai"
            }
        }
    }

    /// Original audio logos opening the boot: LifeRocks Ltd gets a
    /// warm rising major chime over a soft swell; MuseAI gets a
    /// bright sparkle arpeggio. Music keeps playing underneath —
    /// no ducking, no stopping. Charlie can override either with
    /// Documents/disc/logo_liferocks.wav or logo_museai.wav
    /// (wav/mp3/m4a/aiff).
    func logo(_ moment: LogoMoment) {
        activateSession()
        if let url = importedDiscURL(moment.importName),
           let player = try? AVAudioPlayer(contentsOf: url) {
            player.volume = discVolume
            player.play()
            discPlayers.append(player)
            if discPlayers.count > 6 { discPlayers.removeFirst().stop() }
            keepMusicPlaying()
            return
        }
        guard discSoundsOn, discVolume > 0 else { keepMusicPlaying(); return }
        switch moment {
        case .lifeRocks:
            discNoise(seconds: 1.4, gain: 0.06, delay: 0, sweepFrom: 600, sweepTo: 2400, tremolo: 3)
            for (i, freq) in [261.63, 329.63, 392.0, 523.25].enumerated() {
                playTone(freq: freq, seconds: 1.2, gain: 0.16 * discVolume, delay: Double(i) * 0.24)
                playTone(freq: freq / 2, seconds: 1.2, gain: 0.07 * discVolume, delay: Double(i) * 0.24)
            }
        case .museAI:
            for (i, freq) in [659.25, 830.61, 987.77, 1318.51].enumerated() {
                playTone(freq: freq, seconds: 0.8, gain: 0.12 * discVolume,
                         pan: Float(i) * 0.3 - 0.45, delay: Double(i) * 0.16)
                playTone(freq: freq * 2, seconds: 0.45, gain: 0.04 * discVolume,
                         pan: Float(i) * 0.3 - 0.45, delay: Double(i) * 0.16)
            }
            playTone(freq: 440, seconds: 1.0, gain: 0.08 * discVolume, delay: 0.64)
        }
        keepMusicPlaying()
    }

    func footstep(surface: String) {
        stepParity.toggle()
        let pan: Float = stepParity ? 0.25 : -0.25
        let cfg: (Double, Double, Float)
        switch surface {
        case "carpet": cfg = (82, 0.16, 0.30)
        case "wood", "ramp boards": cfg = (155, 0.15, 0.42)
        case "tiles": cfg = (235, 0.12, 0.45)
        case "metal plate", "metal": cfg = (1180, 0.34, 0.30)
        case "grass": cfg = (96, 0.22, 0.28)
        case "bark chips": cfg = (125, 0.18, 0.44)
        case "concrete": cfg = (190, 0.14, 0.42)
        case "car": cfg = (74, 0.14, 0.22)
        case "water": cfg = (520, 0.25, 0.35)
        default: cfg = (120, 0.15, 0.38)
        }
        if surface == "carpet" { playCC0("footstep-carpet", volume: footstepVolume) }
        if surface == "wood" || surface == "ramp boards" { playCC0(stepParity ? "footstep-wood" : "footstep-wood-2", volume: footstepVolume) }
        if surface == "metal plate" { playCC0("metal-plate", volume: footstepVolume) }
        playTone(freq: cfg.0, seconds: cfg.1, gain: cfg.2 * footstepVolume, pan: pan)
        playTone(freq: cfg.0 * 2.7, seconds: cfg.1 * 0.7, gain: cfg.2 * 0.4 * footstepVolume, pan: pan, delay: 0.02)
    }

    func earcon(_ kind: String) {
        switch kind {
        case "wall": playTone(freq: 72, seconds: 0.2, gain: 0.4)
        case "stone": playTone(freq: 180, seconds: 0.15, gain: 0.4)
        case "woodbump": playTone(freq: 240, seconds: 0.15, gain: 0.4)
        case "metalbump": playTone(freq: 1400, seconds: 0.25, gain: 0.3)
        case "glass": playTone(freq: 2400, seconds: 0.2, gain: 0.22)
        case "person": playTone(freq: 392, seconds: 0.18, gain: 0.3); playTone(freq: 523, seconds: 0.22, gain: 0.26, delay: 0.15)
        case "door":
            playCC0("door-open")
            playCC0("latch-keys", volume: 0.6)
            playTone(freq: 330, seconds: 0.14, gain: 0.3)
            playTone(freq: 880, seconds: 0.1, gain: 0.25, delay: 0.3)
        case "doorbeacon": playTone(freq: 1046, seconds: 0.12, gain: 0.14)
        case "object": playTone(freq: 880, seconds: 0.16, gain: 0.28); playTone(freq: 1318, seconds: 0.22, gain: 0.22, delay: 0.14)
        case "npc": playTone(freq: 659, seconds: 0.16, gain: 0.26); playTone(freq: 784, seconds: 0.22, gain: 0.22, delay: 0.15)
        case "event", "success":
            playCC0("bell", volume: 0.6)
            playTone(freq: 523, seconds: 0.3, gain: 0.28)
            playTone(freq: 659, seconds: 0.3, gain: 0.25, delay: 0.18)
            playTone(freq: 784, seconds: 0.45, gain: 0.25, delay: 0.36)
        case "error": playTone(freq: 196, seconds: 0.3, gain: 0.35); playTone(freq: 147, seconds: 0.4, gain: 0.35, delay: 0.2)
        case "portal":
            playTone(freq: 196, seconds: 1.2, gain: 0.25)
            playTone(freq: 294, seconds: 1.2, gain: 0.2, delay: 0.15)
            playTone(freq: 392, seconds: 1.2, gain: 0.16, delay: 0.3)
        case "chest": playTone(freq: 740, seconds: 0.2, gain: 0.3); playTone(freq: 1108, seconds: 0.35, gain: 0.28, delay: 0.18)
        case "push": playTone(freq: 110, seconds: 0.3, gain: 0.4)
        case "heal": playTone(freq: 659, seconds: 0.4, gain: 0.25); playTone(freq: 988, seconds: 0.6, gain: 0.22, delay: 0.25)
        case "hit": playTone(freq: 160, seconds: 0.18, gain: 0.45)
        case "battle": playTone(freq: 262, seconds: 0.2, gain: 0.35); playTone(freq: 262, seconds: 0.2, gain: 0.35, delay: 0.22); playTone(freq: 392, seconds: 0.4, gain: 0.35, delay: 0.44)
        case "car": playTone(freq: 90, seconds: 0.8, gain: 0.3)
        case "bump-road": playTone(freq: 70, seconds: 0.25, gain: 0.5)
        case "swing": playTone(freq: 440, seconds: 0.6, gain: 0.18)
        case "hug": playCC0("cloth-hug"); playTone(freq: 349, seconds: 0.5, gain: 0.25); playTone(freq: 440, seconds: 0.6, gain: 0.2, delay: 0.2)
        default: playTone(freq: 660, seconds: 0.15, gain: 0.25)
        }
    }

    /// CC0 music themes bundled as MP3 resources. No ducking and no
    /// stopping for disc loading, doors or cutscenes: Charlie adjusts
    /// volume/mute in settings, and theme changes crossfade so the
    /// music never gaps whilst the disc is seeking.
    func playMusic(theme: String) {
        activateSession()
        musicStoppedExplicitly = false
        if theme == currentMusic, let player = musicPlayer {
            // Same theme: never restart it for a loading screen.
            player.volume = musicMuted ? 0 : musicVolume
            if !player.isPlaying { player.play() }
            return
        }
        guard let data = cachedData("music-\(theme)", load: { MusicData.data(theme) }),
              let next = try? AVAudioPlayer(data: data) else { return }
        next.numberOfLoops = -1
        next.prepareToPlay()
        let target: Float = musicMuted ? 0 : musicVolume
        if let old = musicPlayer, old.isPlaying {
            // Crossfade old -> new over the disc seek: continuous music.
            fadingMusicPlayer?.stop()
            fadingMusicPlayer = old
            old.setVolume(0, fadeDuration: 1.2)
            next.volume = 0
            next.play()
            next.setVolume(target, fadeDuration: 1.2)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
                self?.fadingMusicPlayer?.stop()
                self?.fadingMusicPlayer = nil
            }
        } else {
            next.volume = target
            next.play()
        }
        musicPlayer = next
        currentMusic = theme
    }

    /// Guarantee music underneath every disc moment. Starts the home
    /// theme if nothing has started yet (boot/menu), resumes if an
    /// interruption paused it, and restores full set volume — disc
    /// loading never ducks or stops it. Only an explicit stopMusic()
    /// or Charlie's own mute/volume settings silence it.
    func keepMusicPlaying() {
        guard !musicStoppedExplicitly else { return }
        activateSession()
        if musicPlayer == nil {
            playMusic(theme: currentMusic.isEmpty ? "home" : currentMusic)
            return
        }
        musicPlayer?.volume = musicMuted ? 0 : musicVolume
        if musicPlayer?.isPlaying != true { musicPlayer?.play() }
    }

    func stopMusic() {
        musicStoppedExplicitly = true
        musicPlayer?.stop()
        fadingMusicPlayer?.stop()
        fadingMusicPlayer = nil
        currentMusic = ""
    }

    var musicStatus: String {
        currentMusic.isEmpty ? "Music stopped." : "Music playing: \(currentMusic), volume \(Int(musicVolume * 100)) percent\(musicMuted ? ", muted" : ""). Keeps playing through disc loading, doors and cutscenes, no ducking."
    }
}
