import CoreHaptics
import GameController
import UIKit

/// DualSense + iPad haptics for every Parallel Blindness interaction.
/// Controller is optional: patterns play on a connected DualSense when
/// available (left/right handles, triggers, adaptive-trigger resistance)
/// and fall back to iPad/iPhone Core Haptics / UIKit feedback otherwise.
enum DualSenseHaptics {
    private struct Pulse { let delay: Double; let duration: Double; let intensity: Float; let sharpness: Float; let locality: GCHapticsLocality }
    private static var engines: [String: CHHapticEngine] = [:]
    private static var deviceEngine: CHHapticEngine?
    private static var started = false

    static var controllerDescription: String {
        guard let c = GCController.controllers().first(where: { $0.haptics != nil }) else { return "No controller connected; iPad haptics active." }
        return "\(c.vendorName ?? "Controller") connected; DualSense haptics active."
    }

    static func start() {
        guard !started else { return }; started = true
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { _ in prepare() }
        NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { _ in engines.removeAll() }
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
        prepare()
    }

    private static func prepare() {
        for controller in GCController.controllers() {
            guard let haptics = controller.haptics else { continue }
            for locality in [GCHapticsLocality.leftHandle, .rightHandle, .leftTrigger, .rightTrigger, .default] where haptics.supportedLocalities.contains(locality) {
                let key = "\(ObjectIdentifier(controller))-\(locality.rawValue)"
                if engines[key] == nil, let engine = haptics.createEngine(withLocality: locality) {
                    engine.isAutoShutdownEnabled = true
                    try? engine.start()
                    engines[key] = engine
                }
            }
        }
        if deviceEngine == nil, CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            deviceEngine = try? CHHapticEngine()
            deviceEngine?.isAutoShutdownEnabled = true
            try? deviceEngine?.start()
        }
    }

    static func play(_ style: String, intensity scale: Double = 1.0) {
        start(); prepare()
        let s = Float(min(max(scale, 0.0), 1.5))
        guard s > 0 else { return }
        let pulses = pattern(style).map { Pulse(delay: $0.delay, duration: $0.duration, intensity: min(1, $0.intensity * s), sharpness: $0.sharpness, locality: $0.locality) }
        adaptiveTriggers(style: style, scale: s)
        var playedOnController = false
        for controller in GCController.controllers() where controller.haptics != nil {
            for locality in Set(pulses.map { $0.locality }) {
                let key = "\(ObjectIdentifier(controller))-\(locality.rawValue)"
                guard let engine = engines[key] else { continue }
                let events = pulses.filter { $0.locality == locality }.map { pulse in
                    CHHapticEvent(eventType: pulse.duration > 0.08 ? .hapticContinuous : .hapticTransient,
                                  parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: pulse.intensity),
                                               CHHapticEventParameter(parameterID: .hapticSharpness, value: pulse.sharpness)],
                                  relativeTime: pulse.delay, duration: pulse.duration)
                }
                if let pattern = try? CHHapticPattern(events: events, parameters: []),
                   let player = try? engine.makePlayer(with: pattern) {
                    try? engine.start(); try? player.start(atTime: CHHapticTimeImmediate)
                    playedOnController = true
                }
            }
        }
        // iPad/iPhone fallback (also a gentle layer when no controller).
        if !playedOnController {
            if let engine = deviceEngine {
                let events = pulses.map { pulse in
                    CHHapticEvent(eventType: pulse.duration > 0.08 ? .hapticContinuous : .hapticTransient,
                                  parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: pulse.intensity),
                                               CHHapticEventParameter(parameterID: .hapticSharpness, value: pulse.sharpness)],
                                  relativeTime: pulse.delay, duration: pulse.duration)
                }
                if let pattern = try? CHHapticPattern(events: events, parameters: []),
                   let player = try? engine.makePlayer(with: pattern) {
                    try? engine.start(); try? player.start(atTime: CHHapticTimeImmediate); return
                }
            }
            let peak = pulses.map { $0.intensity }.max() ?? 0.4
            UIImpactFeedbackGenerator(style: peak > 0.8 ? .heavy : peak > 0.5 ? .medium : .light).impactOccurred(intensity: CGFloat(min(1, peak)))
        }
    }

    private static func adaptiveTriggers(style: String, scale: Float) {
        for controller in GCController.controllers() {
            guard let dualSense = controller.extendedGamepad as? GCDualSenseGamepad else { continue }
            let left = dualSense.leftTrigger, right = dualSense.rightTrigger
            switch style {
            case "carEngine", "carRide", "carBump", "carTurn", "carBrake":
                left.setModeVibrationWithStartPosition( 0.1, amplitude: min(1, 0.55 * scale), frequency: 28)
                right.setModeFeedbackWithStartPosition( 0.15, resistiveStrength: min(1, 0.65 * scale))
            case "door", "wall", "hiddenNear", "portal":
                left.setModeFeedbackWithStartPosition( 0.2, resistiveStrength: min(1, 0.5 * scale))
                right.setModeFeedbackWithStartPosition( 0.2, resistiveStrength: min(1, 0.5 * scale))
            case "hug", "resurrection", "relief", "everlasting":
                left.setModeFeedbackWithStartPosition( 0.3, resistiveStrength: min(1, 0.25 * scale))
                right.setModeFeedbackWithStartPosition( 0.3, resistiveStrength: min(1, 0.25 * scale))
            case "pain", "catheter", "persecution", "finalTest":
                left.setModeWeaponWithStartPosition( 0.25, endPosition: 0.75, resistiveStrength: min(1, 0.8 * scale))
                right.setModeWeaponWithStartPosition( 0.25, endPosition: 0.75, resistiveStrength: min(1, 0.8 * scale))
            default:
                left.setModeOff(); right.setModeOff()
            }
            if !["carEngine", "carRide"].contains(style) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { left.setModeOff(); right.setModeOff() }
            }
        }
    }

    private static func p(_ d: Double, _ dur: Double, _ i: Float, _ sh: Float, _ loc: GCHapticsLocality = .default) -> Pulse { Pulse(delay: d, duration: dur, intensity: i, sharpness: sh, locality: loc) }
    private static func both(_ d: Double, _ dur: Double, _ i: Float, _ sh: Float) -> [Pulse] { [p(d, dur, i, sh, .leftHandle), p(d, dur, i, sh, .rightHandle)] }

    private static func pattern(_ style: String) -> [Pulse] {
        switch style {
        case "button", "light", "choice": return both(0, 0.05, 0.45, 0.7)
        case "select", "medium": return both(0, 0.07, 0.65, 0.6) + both(0.09, 0.05, 0.4, 0.8)
        case "success", "hiddenFound", "resurrection": return both(0, 0.12, 0.5, 0.4) + both(0.14, 0.18, 0.75, 0.5) + both(0.36, 0.3, 0.9, 0.35)
        case "error", "warning", "wall": return both(0, 0.16, 0.95, 0.9) + both(0.2, 0.12, 0.7, 0.8)
        case "door": return [p(0, 0.08, 0.7, 0.9, .leftHandle), p(0.12, 0.35, 0.45, 0.3, .rightHandle), p(0.52, 0.1, 0.8, 0.7, .leftHandle)]
        case "hiddenNear": return (0..<4).flatMap { both(Double($0) * 0.16, 0.05, 0.3 + Float($0) * 0.15, 0.9) }
        case "footstepCarpet": return both(0, 0.12, 0.28, 0.15)
        case "footstepWood": return both(0, 0.07, 0.55, 0.65)
        case "footstepMetal": return both(0, 0.06, 0.8, 1.0) + both(0.09, 0.12, 0.35, 0.9)
        case "footstepGrass", "footstepBark": return both(0, 0.16, 0.35, 0.2) + both(0.1, 0.1, 0.25, 0.3)
        case "footstepConcrete": return both(0, 0.06, 0.7, 0.85)
        case "carEngine": return both(0, 2.8, 0.42, 0.25) + [p(0.4, 0.08, 0.55, 0.4, .leftHandle), p(1.2, 0.08, 0.5, 0.4, .rightHandle), p(2.0, 0.08, 0.55, 0.4, .leftHandle)]
        case "carRide": return both(0, 6.0, 0.4, 0.22)
            + both(0.8, 0.14, 0.85, 0.6) + both(1.7, 0.1, 0.65, 0.5)
            + [p(2.5, 0.7, 0.6, 0.3, .leftHandle), p(2.7, 0.7, 0.35, 0.3, .rightHandle)]
            + both(3.8, 0.18, 0.95, 0.7) + both(4.6, 0.12, 0.7, 0.55)
            + [p(5.3, 0.6, 0.35, 0.3, .leftHandle), p(5.3, 0.6, 0.6, 0.3, .rightHandle)]
        case "speedbump": return both(0, 0.22, 0.95, 0.45) + both(0.3, 0.18, 0.75, 0.4)
        case "speedbumps7": return (0..<7).flatMap { i in both(Double(i) * 1.15, 0.24, 0.8 + Float(i) * 0.025, 0.45) + both(Double(i) * 1.15 + 0.34, 0.18, 0.65, 0.4) }
        case "drivewayDrain": return both(0, 0.14, 0.85, 0.7) + both(0.2, 0.1, 0.55, 0.85) + both(0.42, 0.2, 0.9, 0.55) + both(0.75, 0.12, 0.5, 0.6)
        case "surfaceRubber": return both(0, 0.28, 0.38, 0.12) + both(0.2, 0.2, 0.3, 0.1)
        case "seesaw": return (0..<4).flatMap { i in [p(Double(i) * 1.0, 0.65, i % 2 == 0 ? 0.7 : 0.3, 0.25, .leftHandle), p(Double(i) * 1.0 + 0.35, 0.65, i % 2 == 0 ? 0.3 : 0.7, 0.25, .rightHandle)] } + both(4.1, 0.16, 0.85, 0.6)
        case "phevStart": return both(0, 0.35, 0.18, 0.55) + both(0.45, 0.5, 0.28, 0.7)
        case "motorWhine": return (0..<6).flatMap { both(Double($0) * 0.32, 0.28, 0.22 + Float($0) * 0.07, 0.9) }
        case "petrolJoin": return both(0, 0.8, 0.35, 0.3) + both(0.55, 0.9, 0.65, 0.35) + both(1.2, 0.5, 0.5, 0.3)
        case "chargingPlug": return both(0, 0.09, 0.85, 0.9) + both(0.18, 0.14, 0.65, 0.7) + both(0.45, 0.7, 0.3, 0.45)
        case "regenBrake": return both(0, 1.1, 0.55, 0.65) + both(0.8, 0.7, 0.38, 0.55) + both(1.5, 0.18, 0.7, 0.6)
        case "battery": return both(0, 0.4, 0.3, 0.5) + both(0.5, 0.4, 0.42, 0.55) + both(1.0, 0.55, 0.55, 0.6)
        case "trafficLight": return both(0, 0.08, 0.6, 0.9) + both(0.25, 0.08, 0.6, 0.9) + both(0.5, 0.12, 0.8, 0.9)
        case "crossingBeeps": return (0..<8).flatMap { both(Double($0) * 0.22, 0.07, 0.55, 0.95) }
        case "bridgeJoints": return (0..<5).flatMap { i in both(Double(i) * 0.55, 0.12, 0.9, 0.65) + both(Double(i) * 0.55 + 0.18, 0.09, 0.6, 0.55) }
        case "sharpSpeedbump": return both(0, 0.18, 1.0, 0.75) + both(0.28, 0.22, 0.9, 0.6) + both(0.6, 0.12, 0.55, 0.5)
        case "turnstile": return [p(0, 0.35, 0.65, 0.5, .leftHandle), p(0.3, 0.35, 0.65, 0.5, .rightHandle), p(0.65, 0.12, 0.85, 0.7, .leftHandle)]
        case "trolley": return (0..<6).flatMap { i in both(Double(i) * 0.34, 0.1, i % 3 == 2 ? 0.85 : 0.4, 0.7) }
        case "floorCrack": return both(0, 0.07, 0.8, 0.9) + both(0.14, 0.1, 0.45, 0.7)
        case "peopleBump": return both(0, 0.28, 0.55, 0.25) + both(0.35, 0.2, 0.35, 0.2)
        case "queueCheckout": return both(0, 0.1, 0.45, 0.7) + both(0.35, 0.1, 0.5, 0.75) + both(0.7, 0.16, 0.75, 0.85)
        case "catheterPressure": return both(0, 1.2, 0.55, 0.45) + both(0.9, 1.0, 0.75, 0.55)
        case "catheterPain": return [p(0, 0.7, 0.85, 0.8, .leftHandle), p(0.45, 0.7, 0.85, 0.8, .rightHandle)] + both(1.25, 0.45, 0.95, 0.85)
        case "hugSqueeze": return both(0, 1.0, 0.5, 0.15) + both(0.7, 1.1, 0.75, 0.12) + both(1.6, 0.9, 0.45, 0.1)
        case "catheterRelief": return both(0, 0.9, 0.6, 0.25) + both(0.7, 1.1, 0.35, 0.15) + both(1.6, 0.8, 0.22, 0.1)
        case "carBump": return both(0, 0.13, 1.0, 0.65) + both(0.2, 0.09, 0.6, 0.5)
        case "carTurn": return [p(0, 0.8, 0.75, 0.3, .leftHandle), p(0.15, 0.8, 0.35, 0.3, .rightHandle)]
        case "carBrake": return both(0, 0.7, 0.55, 0.45) + both(0.75, 0.16, 0.9, 0.7)
        case "swing": return (0..<3).flatMap { i in [p(Double(i) * 0.9, 0.55, 0.35 + Float(i) * 0.15, 0.25, .leftHandle), p(Double(i) * 0.9 + 0.3, 0.55, 0.35 + Float(i) * 0.15, 0.25, .rightHandle)] }
        case "roundabout": return (0..<6).map { i in p(Double(i) * 0.28, 0.22, 0.55, 0.35, i % 2 == 0 ? .leftHandle : .rightHandle) }
        case "hug", "everlasting": return both(0, 0.9, 0.45, 0.15) + both(0.5, 0.9, 0.65, 0.12) + both(1.1, 0.7, 0.4, 0.1)
        case "bodily": return both(0, 0.18, 0.6, 0.3) + both(0.25, 0.12, 0.45, 0.5) + both(0.45, 0.2, 0.55, 0.25)
        case "sick": return both(0, 0.7, 0.35, 0.15) + both(0.8, 0.5, 0.28, 0.12)
        case "catheter", "pain": return both(0, 0.5, 0.75, 0.75) + both(0.55, 0.35, 0.95, 0.85) + both(1.0, 0.25, 0.6, 0.6)
        case "relief": return both(0, 0.8, 0.55, 0.2) + both(0.6, 0.9, 0.35, 0.12)
        case "portal": return (0..<8).flatMap { both(Double($0) * 0.18, 0.16, 0.25 + Float($0) * 0.09, 0.55) }
        case "news", "daniel", "persecution", "finalTest": return both(0, 0.25, 0.9, 0.8) + both(0.35, 0.25, 0.75, 0.7) + both(0.7, 0.45, 1.0, 0.85)
        case "ministry", "meeting", "thousand": return both(0, 0.35, 0.35, 0.2) + both(0.45, 0.35, 0.45, 0.18)
        case "shops", "park": return both(0, 0.09, 0.5, 0.6) + both(0.16, 0.09, 0.6, 0.55) + both(0.32, 0.14, 0.7, 0.5)
        default: return both(0, 0.06, 0.5, 0.6)
        }
    }
}
