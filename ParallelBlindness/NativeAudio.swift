import AVFoundation
import Foundation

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
    private var soundPlayers: [AVAudioPlayer] = []
    var soundVolume: Float = 0.8

    /// Play a bundled CC0 sound by name (see CC0-SOUNDS-LICENCE-LOG.md).
    func playCC0(_ name: String, volume: Float = 1.0) {
        activateSession()
        guard let data = SoundData.data(name),
              let player = try? AVAudioPlayer(data: data) else { return }
        player.volume = soundVolume * volume
        player.play()
        soundPlayers.append(player)
        if soundPlayers.count > 12 { soundPlayers.removeFirst() }
    }
    private var currentMusic = ""
    var musicVolume: Float = 0.35 { didSet { musicPlayer?.volume = musicVolume } }
    var musicMuted = false { didSet { musicPlayer?.volume = musicMuted ? 0 : musicVolume } }
    var sonarVolume: Float = 0.8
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

    /// CC0 music themes bundled as MP3 resources. No ducking: Charlie
    /// adjusts volume/mute in settings.
    func playMusic(theme: String) {
        activateSession()
        if theme == currentMusic && musicPlayer?.isPlaying == true { return }
        guard let data = MusicData.data(theme) else { return }
        do {
            musicPlayer = try AVAudioPlayer(data: data)
            musicPlayer?.numberOfLoops = -1
            musicPlayer?.volume = musicMuted ? 0 : musicVolume
            musicPlayer?.play()
            currentMusic = theme
        } catch {
            currentMusic = ""
        }
    }

    func stopMusic() {
        musicPlayer?.stop()
        currentMusic = ""
    }

    var musicStatus: String {
        currentMusic.isEmpty ? "Music stopped." : "Music playing: \(currentMusic), volume \(Int(musicVolume * 100)) percent\(musicMuted ? ", muted" : "")."
    }
}
