import Combine
import CoreHaptics
import Foundation
import GameController
import UIKit

/// DualSense + iPad haptics for every Parallel Blindness interaction.
/// Simplified for reliable compilation: one controller engine (handles
/// locality, falling back to default), no adaptive-trigger API, no
/// locality dictionary. Controller optional; iPad/iPhone Core Haptics
/// and UIKit feedback are the fallback.
enum DualSenseHaptics {
    private struct Pulse {
        let delay: Double
        let duration: Double
        let intensity: Float
        let sharpness: Float
    }

    private static var controllerEngine: CHHapticEngine?
    private static var deviceEngine: CHHapticEngine?
    private static var started = false

    static var controllerDescription: String {
        let controllers = GCController.controllers()
        for controller in controllers {
            if controller.haptics != nil {
                let name = controller.vendorName ?? "Controller"
                return name + " connected; DualSense haptics active."
            }
        }
        return "No controller connected; iPad haptics active."
    }

    static func start() {
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
        if started { prepare(); return }
        started = true
        prepare()
    }

    private static func prepare() {
        if controllerEngine == nil {
            for controller in GCController.controllers() {
                if let haptics = controller.haptics {
                    if let engine = haptics.createEngine(withLocality: GCHapticsLocality.handles) {
                        controllerEngine = engine
                    } else if let engine = haptics.createEngine(withLocality: GCHapticsLocality.default) {
                        controllerEngine = engine
                    }
                    if controllerEngine != nil { break }
                }
            }
            if let engine = controllerEngine {
                engine.isAutoShutdownEnabled = true
                do { try engine.start() } catch { }
            }
        }
        if deviceEngine == nil {
            let capabilities = CHHapticEngine.capabilitiesForHardware()
            if capabilities.supportsHaptics {
                do {
                    let engine = try CHHapticEngine()
                    engine.isAutoShutdownEnabled = true
                    try engine.start()
                    deviceEngine = engine
                } catch {
                    deviceEngine = nil
                }
            }
        }
    }

    static func play(_ style: String, intensity scale: Double = 1.0) {
        start()
        prepare()
        var clamped = scale
        if clamped < 0.0 { clamped = 0.0 }
        if clamped > 1.5 { clamped = 1.5 }
        if clamped == 0.0 { return }
        let factor = Float(clamped)
        var pulses: [Pulse] = []
        for pulse in pattern(style) {
            var value = pulse.intensity * factor
            if value > 1.0 { value = 1.0 }
            pulses.append(Pulse(delay: pulse.delay, duration: pulse.duration, intensity: value, sharpness: pulse.sharpness))
        }
        if let engine = controllerEngine {
            if playPulses(pulses, on: engine) { return }
        }
        if let engine = deviceEngine {
            if playPulses(pulses, on: engine) { return }
        }
        var peak: Float = 0.4
        for pulse in pulses {
            if pulse.intensity > peak { peak = pulse.intensity }
        }
        var feedbackStyle = UIImpactFeedbackGenerator.FeedbackStyle.light
        if peak > 0.8 {
            feedbackStyle = UIImpactFeedbackGenerator.FeedbackStyle.heavy
        } else if peak > 0.5 {
            feedbackStyle = UIImpactFeedbackGenerator.FeedbackStyle.medium
        }
        let generator = UIImpactFeedbackGenerator(style: feedbackStyle)
        generator.impactOccurred(intensity: CGFloat(peak))
    }

    private static func playPulses(_ pulses: [Pulse], on engine: CHHapticEngine) -> Bool {
        var events: [CHHapticEvent] = []
        for pulse in pulses {
            let intensityParameter = CHHapticEventParameter(parameterID: CHHapticEvent.ParameterID.hapticIntensity, value: pulse.intensity)
            let sharpnessParameter = CHHapticEventParameter(parameterID: CHHapticEvent.ParameterID.hapticSharpness, value: pulse.sharpness)
            var eventType = CHHapticEvent.EventType.hapticTransient
            if pulse.duration > 0.08 {
                eventType = CHHapticEvent.EventType.hapticContinuous
            }
            let event = CHHapticEvent(eventType: eventType,
                                      parameters: [intensityParameter, sharpnessParameter],
                                      relativeTime: pulse.delay,
                                      duration: pulse.duration)
            events.append(event)
        }
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try engine.start()
            try player.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            return false
        }
    }

    private static func p(_ delay: Double, _ duration: Double, _ intensity: Float, _ sharpness: Float) -> Pulse {
        return Pulse(delay: delay, duration: duration, intensity: intensity, sharpness: sharpness)
    }

    private static func repeated(count: Int, spacing: Double, duration: Double, intensity: Float, sharpness: Float) -> [Pulse] {
        var result: [Pulse] = []
        var index = 0
        while index < count {
            result.append(p(Double(index) * spacing, duration, intensity, sharpness))
            index += 1
        }
        return result
    }

    private static func pattern(_ style: String) -> [Pulse] {
        switch style {
        case "button", "light", "choice":
            return [p(0.0, 0.05, 0.45, 0.7)]
        case "select", "medium":
            return [p(0.0, 0.07, 0.65, 0.6), p(0.09, 0.05, 0.4, 0.8)]
        case "success", "hiddenFound", "resurrection":
            return [p(0.0, 0.12, 0.5, 0.4), p(0.14, 0.18, 0.75, 0.5), p(0.36, 0.3, 0.9, 0.35)]
        case "error", "warning", "wall":
            return [p(0.0, 0.16, 0.95, 0.9), p(0.2, 0.12, 0.7, 0.8)]
        case "door":
            return [p(0.0, 0.08, 0.7, 0.9), p(0.12, 0.35, 0.45, 0.3), p(0.52, 0.1, 0.8, 0.7)]
        case "hiddenNear":
            return repeated(count: 4, spacing: 0.16, duration: 0.05, intensity: 0.55, sharpness: 0.9)
        case "footstepCarpet":
            return [p(0.0, 0.12, 0.28, 0.15)]
        case "footstepWood":
            return [p(0.0, 0.07, 0.55, 0.65)]
        case "footstepMetal":
            return [p(0.0, 0.06, 0.8, 1.0), p(0.09, 0.12, 0.35, 0.9)]
        case "footstepGrass", "footstepBark":
            return [p(0.0, 0.16, 0.35, 0.2), p(0.1, 0.1, 0.25, 0.3)]
        case "footstepConcrete":
            return [p(0.0, 0.06, 0.7, 0.85)]
        case "carEngine":
            return [p(0.0, 2.8, 0.42, 0.25), p(0.4, 0.08, 0.55, 0.4), p(1.2, 0.08, 0.5, 0.4), p(2.0, 0.08, 0.55, 0.4)]
        case "carRide":
            return [p(0.0, 6.0, 0.4, 0.22), p(0.8, 0.14, 0.85, 0.6), p(1.7, 0.1, 0.65, 0.5),
                    p(2.5, 0.7, 0.6, 0.3), p(3.8, 0.18, 0.95, 0.7), p(4.6, 0.12, 0.7, 0.55),
                    p(5.3, 0.6, 0.6, 0.3)]
        case "speedbump":
            return [p(0.0, 0.22, 0.95, 0.45), p(0.3, 0.18, 0.75, 0.4)]
        case "speedbumps7":
            var result: [Pulse] = []
            var index = 0
            while index < 7 {
                let base = Double(index) * 1.15
                result.append(p(base, 0.24, 0.85, 0.45))
                result.append(p(base + 0.34, 0.18, 0.65, 0.4))
                index += 1
            }
            return result
        case "drivewayDrain":
            return [p(0.0, 0.14, 0.85, 0.7), p(0.2, 0.1, 0.55, 0.85), p(0.42, 0.2, 0.9, 0.55), p(0.75, 0.12, 0.5, 0.6)]
        case "surfaceRubber":
            return [p(0.0, 0.28, 0.38, 0.12), p(0.2, 0.2, 0.3, 0.1)]
        case "seesaw", "swing":
            return repeated(count: 4, spacing: 0.9, duration: 0.55, intensity: 0.5, sharpness: 0.25)
        case "phevStart":
            return [p(0.0, 0.35, 0.18, 0.55), p(0.45, 0.5, 0.28, 0.7)]
        case "motorWhine":
            return repeated(count: 6, spacing: 0.32, duration: 0.28, intensity: 0.4, sharpness: 0.9)
        case "petrolJoin":
            return [p(0.0, 0.8, 0.35, 0.3), p(0.55, 0.9, 0.65, 0.35), p(1.2, 0.5, 0.5, 0.3)]
        case "chargingPlug":
            return [p(0.0, 0.09, 0.85, 0.9), p(0.18, 0.14, 0.65, 0.7), p(0.45, 0.7, 0.3, 0.45)]
        case "regenBrake":
            return [p(0.0, 1.1, 0.55, 0.65), p(0.8, 0.7, 0.38, 0.55), p(1.5, 0.18, 0.7, 0.6)]
        case "battery":
            return [p(0.0, 0.4, 0.3, 0.5), p(0.5, 0.4, 0.42, 0.55), p(1.0, 0.55, 0.55, 0.6)]
        case "trafficLight":
            return [p(0.0, 0.08, 0.6, 0.9), p(0.25, 0.08, 0.6, 0.9), p(0.5, 0.12, 0.8, 0.9)]
        case "crossingBeeps":
            return repeated(count: 8, spacing: 0.22, duration: 0.07, intensity: 0.55, sharpness: 0.95)
        case "bridgeJoints":
            return repeated(count: 5, spacing: 0.55, duration: 0.12, intensity: 0.9, sharpness: 0.65)
        case "sharpSpeedbump":
            return [p(0.0, 0.18, 1.0, 0.75), p(0.28, 0.22, 0.9, 0.6), p(0.6, 0.12, 0.55, 0.5)]
        case "turnstile":
            return [p(0.0, 0.35, 0.65, 0.5), p(0.3, 0.35, 0.65, 0.5), p(0.65, 0.12, 0.85, 0.7)]
        case "trolley":
            return repeated(count: 6, spacing: 0.34, duration: 0.1, intensity: 0.55, sharpness: 0.7)
        case "floorCrack":
            return [p(0.0, 0.07, 0.8, 0.9), p(0.14, 0.1, 0.45, 0.7)]
        case "peopleBump":
            return [p(0.0, 0.28, 0.55, 0.25), p(0.35, 0.2, 0.35, 0.2)]
        case "queueCheckout":
            return [p(0.0, 0.1, 0.45, 0.7), p(0.35, 0.1, 0.5, 0.75), p(0.7, 0.16, 0.75, 0.85)]
        case "catheterPressure":
            return [p(0.0, 1.2, 0.55, 0.45), p(0.9, 1.0, 0.75, 0.55)]
        case "catheterPain", "catheter", "pain":
            return [p(0.0, 0.7, 0.85, 0.8), p(0.45, 0.7, 0.85, 0.8), p(1.25, 0.45, 0.95, 0.85)]
        case "hugSqueeze", "hug", "everlasting":
            return [p(0.0, 1.0, 0.5, 0.15), p(0.7, 1.1, 0.75, 0.12), p(1.6, 0.9, 0.45, 0.1)]
        case "catheterRelief", "relief":
            return [p(0.0, 0.9, 0.6, 0.25), p(0.7, 1.1, 0.35, 0.15), p(1.6, 0.8, 0.22, 0.1)]
        case "carBump":
            return [p(0.0, 0.13, 1.0, 0.65), p(0.2, 0.09, 0.6, 0.5)]
        case "carTurn":
            return [p(0.0, 0.8, 0.75, 0.3), p(0.15, 0.8, 0.35, 0.3)]
        case "carBrake":
            return [p(0.0, 0.7, 0.55, 0.45), p(0.75, 0.16, 0.9, 0.7)]
        case "roundabout":
            return repeated(count: 6, spacing: 0.28, duration: 0.22, intensity: 0.55, sharpness: 0.35)
        case "bodily":
            return [p(0.0, 0.18, 0.6, 0.3), p(0.25, 0.12, 0.45, 0.5), p(0.45, 0.2, 0.55, 0.25)]
        case "sick":
            return [p(0.0, 0.7, 0.35, 0.15), p(0.8, 0.5, 0.28, 0.12)]
        case "portal":
            return repeated(count: 8, spacing: 0.18, duration: 0.16, intensity: 0.55, sharpness: 0.55)
        case "news", "daniel", "persecution", "finalTest":
            return [p(0.0, 0.25, 0.9, 0.8), p(0.35, 0.25, 0.75, 0.7), p(0.7, 0.45, 1.0, 0.85)]
        case "ministry", "meeting", "thousand":
            return [p(0.0, 0.35, 0.35, 0.2), p(0.45, 0.35, 0.45, 0.18)]
        case "shops", "park":
            return [p(0.0, 0.09, 0.5, 0.6), p(0.16, 0.09, 0.6, 0.55), p(0.32, 0.14, 0.7, 0.5)]
        default:
            return [p(0.0, 0.06, 0.5, 0.6)]
        }
    }
}

// MARK: - Controller input (DualSense / extended / micro gamepads)


enum ControllerAction: String, Equatable {
    case north, south, east, west
    case turnLeft, turnRight
    case primary, back, square, voices
    case menu, settings, chapters
    case encourage, examine, listen, scan, complete
    case connected, disconnected
}

struct ControllerEvent: Equatable {
    let id: Int
    let action: ControllerAction
    let label: String
}

/// Polls GameController directly. Polling (rather than relying only on
/// value-changed handlers) is deliberate: it keeps working inside
/// LiveContainer and when a controller connects after launch.
/// D-pad and left stick move with repeat; right stick turns;
/// Cross/A interact, Circle/B back, Square/X new/encourage,
/// Triangle/Y voices, L1/R1 turn, L2 listen, R2 scan,
/// Create menu, Options settings, L3 examine, R3 complete chapter.
final class ControllerInput: ObservableObject {
    @Published var event: ControllerEvent?
    @Published var status = "Checking for DualSense or another controller."

    private var timer: Timer?
    private var previousButtons: [String: Bool] = [:]
    private var sequence = 0
    private var wasConnected = false
    private var lastDirection: ControllerAction?
    private var lastDirectionAt = Date.distantPast
    private var lastTurn: ControllerAction?
    private var lastTurnAt = Date.distantPast

    func start() {
        DualSenseHaptics.start()
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
        guard timer == nil else { poll(); return }
        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            self?.poll()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        poll()
    }

    private func emit(_ action: ControllerAction, _ label: String) {
        sequence += 1
        event = ControllerEvent(id: sequence, action: action, label: label)
    }

    private func setStatus(_ text: String) {
        if status != text { status = text }
    }

    private func poll() {
        let controllers = GCController.controllers()
        guard let controller = controllers.first(where: { $0.extendedGamepad != nil || $0.microGamepad != nil }) else {
            if wasConnected {
                wasConnected = false
                previousButtons = [:]
                lastDirection = nil
                lastTurn = nil
                setStatus("No controller connected. Touch and keyboard ready.")
                emit(.disconnected, "Controller disconnected. Touch and keyboard ready.")
            } else {
                setStatus("No controller connected. Touch and keyboard ready.")
            }
            return
        }

        let name = controller.vendorName ?? "Controller"
        setStatus("\(name) connected. D-pad or left stick moves. Cross interacts. Triangle chooses voices. Circle goes back. Options opens settings.")
        if !wasConnected {
            wasConnected = true
            previousButtons = [:]
            emit(.connected, "\(name) connected. Cross interacts, Triangle chooses voices, D-pad moves.")
        }

        var states: [(String, Bool, ControllerAction, String)] = []
        var direction: ControllerAction?
        var turn: ControllerAction?

        if let pad = controller.extendedGamepad {
            states = [
                ("a", pad.buttonA.isPressed, .primary, "Cross"),
                ("b", pad.buttonB.isPressed, .back, "Circle"),
                ("x", pad.buttonX.isPressed, .square, "Square"),
                ("y", pad.buttonY.isPressed, .voices, "Triangle"),
                ("l1", pad.leftShoulder.isPressed, .turnLeft, "L1"),
                ("r1", pad.rightShoulder.isPressed, .turnRight, "R1"),
                ("l2", pad.leftTrigger.value > 0.45, .listen, "L2"),
                ("r2", pad.rightTrigger.value > 0.45, .scan, "R2"),
                ("create", pad.buttonOptions?.isPressed ?? false, .menu, "Create"),
                ("options", pad.buttonMenu.isPressed, .settings, "Options"),
                ("l3", pad.leftThumbstickButton?.isPressed ?? false, .examine, "L3"),
                ("r3", pad.rightThumbstickButton?.isPressed ?? false, .complete, "R3"),
            ]
            if pad.dpad.up.isPressed { direction = .north }
            else if pad.dpad.down.isPressed { direction = .south }
            else if pad.dpad.left.isPressed { direction = .west }
            else if pad.dpad.right.isPressed { direction = .east }
            else {
                let x = pad.leftThumbstick.xAxis.value
                let y = pad.leftThumbstick.yAxis.value
                if max(abs(x), abs(y)) > 0.55 {
                    direction = abs(y) >= abs(x) ? (y > 0 ? .north : .south) : (x > 0 ? .east : .west)
                }
            }
            let rx = pad.rightThumbstick.xAxis.value
            if rx < -0.6 { turn = .turnLeft }
            else if rx > 0.6 { turn = .turnRight }
        } else if let pad = controller.microGamepad {
            states = [
                ("a", pad.buttonA.isPressed, .primary, "Cross"),
                ("x", pad.buttonX.isPressed, .square, "Square"),
                ("options", pad.buttonMenu.isPressed, .settings, "Options"),
            ]
            if pad.dpad.up.isPressed { direction = .north }
            else if pad.dpad.down.isPressed { direction = .south }
            else if pad.dpad.left.isPressed { direction = .west }
            else if pad.dpad.right.isPressed { direction = .east }
        }

        for (key, pressed, action, label) in states {
            let wasPressed = previousButtons[key] ?? false
            if pressed && !wasPressed { emit(action, label) }
            previousButtons[key] = pressed
        }

        let now = Date()
        if let direction {
            if direction != lastDirection || now.timeIntervalSince(lastDirectionAt) >= 0.46 {
                emit(direction, direction.rawValue.capitalized)
                lastDirection = direction
                lastDirectionAt = now
            }
        } else {
            lastDirection = nil
        }
        if let turn {
            if turn != lastTurn || now.timeIntervalSince(lastTurnAt) >= 0.38 {
                emit(turn, turn == .turnLeft ? "Turn left" : "Turn right")
                lastTurn = turn
                lastTurnAt = now
            }
        } else {
            lastTurn = nil
        }
    }
}
