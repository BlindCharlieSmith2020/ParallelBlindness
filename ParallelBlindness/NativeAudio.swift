import AVFoundation
import Foundation

/// Native audio engine: generated footsteps/earcons, continuous Manamon
/// cardinal wall sonar, land/water sonar, door beacons and CC0 music.
/// Charlie's imported sonar WAVs (Documents/sonar/wall_north.wav etc.)
/// override the generated tones. No proprietary sounds are bundled.
final class NativeAudio {
    static let shared = NativeAudio()

    private let engine = AVAudioEngine()
    private var started = false
    private var sonarPlayers: [String: AVAudioPlayerNode] = [:]
    private var sonarGains: [String: AVAudioMixerNode] = [:]
    private var effectPlayers: [AVAudioPlayerNode] = []
    private var musicPlayer: AVAudioPlayer?
    private var soundPlayers: [AVAudioPlayer] = []
    var soundVolume: Float = 0.8

    /// Play a bundled CC0 sound by name (see CC0-SOUNDS-LICENCE-LOG.md).
    func playCC0(_ name: String, volume: Float = 1.0) {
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

    func start() {
        if started { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        do {
            try engine.start()
            started = true
        } catch {
            started = false
        }
    }

    private func makeBuffer(seconds: Double, fill: (Int, Double) -> Float) -> AVAudioPCMBuffer? {
        let rate = 44100.0
        let frames = AVAudioFrameCount(seconds * rate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let data = buffer.floatChannelData else { return nil }
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            data[0][i] = fill(i, Double(i) / rate)
        }
        return buffer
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
        let frameCount = Int(loopSeconds * 44100)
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
        guard started else { return }
        let specs: [(String, Double, Float, Double, Int)] = [
            ("wall_north", 220.0, 0.0, 5.6, north),
            ("wall_south", 146.83, 0.0, 3.8, south),
            ("wall_west", 440.0, -0.85, 9.0, west),
            ("wall_east", 880.0, 0.85, 9.1, east),
        ]
        for (name, freq, pan, wobble, dist) in specs {
            let gain: Float = (enabled && dist <= range)
                ? sonarVolume * 0.16 / pow(Float(max(1, dist)), 0.8) : 0
            setLoop(name: name, freq: freq, pan: pan, wobble: wobble, gain: gain, seconds: 2.0)
        }
        let landGain: Float = enabled && ["grass", "bark chips", "concrete"].contains(surface) ? sonarVolume * 0.05 : 0
        setLoop(name: "land", freq: 10200, pan: 0, wobble: 2.0, gain: landGain, seconds: 1.0)
        let waterGain: Float = enabled && surface == "water" ? sonarVolume * 0.09 : 0
        setLoop(name: "water", freq: 1200, pan: 0, wobble: 3.0, gain: waterGain, seconds: 3.0)
    }

    private func setLoop(name: String, freq: Double, pan: Float, wobble: Double, gain: Float, seconds: Double) {
        if sonarPlayers[name] == nil {
            let player = AVAudioPlayerNode()
            let mixer = AVAudioMixerNode()
            engine.attach(player)
            engine.attach(mixer)
            engine.connect(player, to: mixer, format: nil)
            engine.connect(mixer, to: engine.mainMixerNode, format: nil)
            player.pan = pan
            sonarPlayers[name] = player
            sonarGains[name] = mixer
            if let buf = toneBuffer(freq: freq, seconds: seconds, wobble: wobble, noiseMix: name == "land" ? 0.9 : 0.25) {
                player.scheduleBuffer(buf, at: nil, options: [.loops], completionHandler: nil)
            }
            player.play()
        }
        sonarGains[name]?.outputVolume = gain
    }

    func stopSonar() {
        for (_, mixer) in sonarGains { mixer.outputVolume = 0 }
    }

    func playTone(freq: Double, seconds: Double = 0.18, gain: Float = 0.25, pan: Float = 0, delay: Double = 0) {
        start()
        guard started, let buf = toneBuffer(freq: freq, seconds: seconds, wobble: 0, noiseMix: 0.05) else { return }
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: nil)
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
