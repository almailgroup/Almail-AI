import CoreHaptics

/// The moments that can be felt. Each has a feel of its own.
enum Haptic: CaseIterable {
    /// Buttons and choices.
    case tap, on, off, think, lift, fresh, scene, bells
    case sidebarOpened, sidebarClosed, notch, halfway
    case send, thinking, searching, replyStarted, typing, newLine, replyEnded, stop, error
    case copy, pin, attach, delete, undo, land
    case listening, heard

    var beats: [Beat] {
        switch self {
        case .tap: [.tap(0, 0.5, sharp: 0.45)]
        case .on: [.tap(0, 0.35, sharp: 0.25), .tap(0.08, 0.75, sharp: 0.65)]
        case .off: [.tap(0, 0.6, sharp: 0.55), .tap(0.08, 0.3, sharp: 0.15)]
        // Sparks, one after another.
        case .think: [.tap(0, 0.25, sharp: 0.3), .tap(0.07, 0.4, sharp: 0.45), .tap(0.14, 0.6, sharp: 0.6), .tap(0.21, 0.9, sharp: 0.85)]
        case .lift: [.hum(0, for: 0.1, from: 0.1, to: 0.45, sharp: 0.1, 0.5), .tap(0.11, 0.5, sharp: 0.5)]
        // A page turned over.
        case .fresh: [.hum(0, for: 0.12, from: 0.35, to: 0.05, sharp: 0.9, 0.3), .tap(0.14, 0.6, sharp: 0.35)]
        // A wave that comes and goes.
        case .scene: [.hum(0, for: 0.2, from: 0, to: 0.6, sharp: 0, 0.5), .hum(0.21, for: 0.24, from: 0.6, to: 0, sharp: 0.5, 0)]
        // Sleigh bells.
        case .bells: [.tap(0, 0.7, sharp: 1), .tap(0.07, 0.4, sharp: 0.9), .tap(0.15, 0.75, sharp: 1), .tap(0.22, 0.4, sharp: 0.9), .tap(0.3, 0.9, sharp: 1), .tap(0.37, 0.5, sharp: 0.9), .tap(0.45, 0.35, sharp: 0.8)]
        // Slides out and settles, or slides back and shuts.
        case .sidebarOpened: [.hum(0, for: 0.2, from: 0.05, to: 0.55, sharp: 0, 0.35), .tap(0.21, 0.75, sharp: 0.2), .tap(0.29, 0.25, sharp: 0.1)]
        case .sidebarClosed: [.hum(0, for: 0.16, from: 0.5, to: 0.05, sharp: 0.35, 0), .tap(0.17, 0.65, sharp: 0.6)]
        // Notches under the finger while the sidebar is dragged.
        case .notch: [.tap(0, 0.4, sharp: 0.75)]
        case .halfway: [.tap(0, 0.85, sharp: 0.4)]
        // Winds up, lets go, and is away.
        case .send: [.hum(0, for: 0.11, from: 0.1, to: 0.7, sharp: 0.1, 0.8), .tap(0.12, 1, sharp: 0.55), .hum(0.14, for: 0.14, from: 0.4, to: 0, sharp: 0.7, 0.2)]
        // A heartbeat.
        case .thinking: [.tap(0, 0.45, sharp: 0), .tap(0.13, 0.3, sharp: 0)]
        // Looks around.
        case .searching: [.tap(0, 0.3, sharp: 0.8), .tap(0.09, 0.45, sharp: 0.6), .tap(0.18, 0.3, sharp: 0.8), .tap(0.27, 0.45, sharp: 0.6)]
        case .replyStarted: [.hum(0, for: 0.14, from: 0, to: 0.35, sharp: 0.1, 0.4), .tap(0.15, 0.45, sharp: 0.4)]
        case .typing: [.tap(0, 0.32, sharp: 0.4)]
        case .newLine: [.tap(0, 0.5, sharp: 0.15)]
        case .replyEnded: [.tap(0, 0.4, sharp: 0.3), .tap(0.1, 0.65, sharp: 0.5), .tap(0.2, 0.95, sharp: 0.7), .hum(0.21, for: 0.2, from: 0.3, to: 0, sharp: 0.2, 0)]
        case .stop: [.tap(0, 1, sharp: 1), .tap(0.05, 0.5, sharp: 0.1)]
        case .error: [.tap(0, 0.95, sharp: 0.8), .tap(0.09, 0.95, sharp: 0.8), .tap(0.2, 0.6, sharp: 0.2)]
        case .copy: [.tap(0, 0.55, sharp: 1), .tap(0.06, 0.45, sharp: 1)]
        case .pin: [.tap(0, 1, sharp: 0.8), .hum(0.02, for: 0.1, from: 0.45, to: 0, sharp: 0.3, 0)]
        case .attach: [.tap(0, 0.35, sharp: 0.2), .tap(0.09, 0.8, sharp: 0.4)]
        // A thud that fades, and the same thing backwards.
        case .delete: [.tap(0, 1, sharp: 0.15), .hum(0.03, for: 0.3, from: 0.7, to: 0, sharp: 0.25, 0)]
        case .undo: [.hum(0, for: 0.22, from: 0, to: 0.6, sharp: 0, 0.4), .tap(0.23, 0.85, sharp: 0.5)]
        // Falls to the end of the chat.
        case .land: [.hum(0, for: 0.18, from: 0.1, to: 0.45, sharp: 0.6, 0.1), .tap(0.19, 0.7, sharp: 0.15)]
        case .listening: [.hum(0, for: 0.2, from: 0.1, to: 0.7, sharp: 0.1, 0.8)]
        case .heard: [.hum(0, for: 0.2, from: 0.7, to: 0.05, sharp: 0.8, 0.1)]
        }
    }

    /// One part of a haptic: a tap, or a hum that changes as it goes. Strength and sharpness go from 0 to 1.
    struct Beat: Hashable {
        var start: Double
        var length: Double
        var from: Float
        var to: Float
        var sharpness: Float
        var endSharpness: Float

        static func tap(_ start: Double, _ strength: Float, sharp: Float) -> Beat {
            Beat(start: start, length: 0, from: strength, to: strength, sharpness: sharp, endSharpness: sharp)
        }

        static func hum(_ start: Double, for length: Double, from: Float, to: Float, sharp: Float, _ endSharp: Float) -> Beat {
            Beat(start: start, length: length, from: from, to: to, sharpness: sharp, endSharpness: endSharp)
        }
    }

    func pattern(strength: Float = 1) throws -> CHHapticPattern {
        var events: [CHHapticEvent] = []
        var curves: [CHHapticParameterCurve] = []
        for beat in beats {
            let isHum = beat.length > 0
            let parameters = [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: (isHum ? 1 : beat.from) * strength),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: beat.sharpness),
            ]
            events.append(CHHapticEvent(eventType: isHum ? .hapticContinuous : .hapticTransient, parameters: parameters, relativeTime: beat.start, duration: beat.length))
            if isHum {
                // Both go back to normal at the end, for the tap that may follow.
                curves.append(curve(.hapticIntensityControl, over: beat, from: beat.from, to: beat.to, then: 1))
                curves.append(curve(.hapticSharpnessControl, over: beat, from: 0, to: beat.endSharpness - beat.sharpness, then: 0))
            }
        }
        return try CHHapticPattern(events: events, parameterCurves: curves)
    }

    private func curve(_ parameter: CHHapticDynamicParameter.ID, over beat: Beat, from: Float, to: Float, then rest: Float) -> CHHapticParameterCurve {
        CHHapticParameterCurve(
            parameterID: parameter,
            controlPoints: [(0, from), (beat.length, to), (beat.length + 0.005, rest)].map { .init(relativeTime: $0.0, value: $0.1) },
            relativeTime: beat.start)
    }
}

/// Plays haptics away from the main thread. Devices without them, such as iPads, stay still.
actor HapticPlayer {
    static let shared = HapticPlayer()

    private let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?

    /// Gets ready, so the first haptic isn't late.
    static func wake() {
        Task { await shared.warmUp() }
    }

    /// Lets go while the app isn't on screen, to save the battery.
    static func rest() {
        Task { await shared.stop() }
    }

    func play(_ haptic: Haptic, strength: Float) {
        guard isSupported, strength > 0 else { return }
        do {
            try start(haptic, strength: strength)
        } catch {
            // iOS may have taken the engine away, so this tries once more with a new one.
            engine = nil
            try? start(haptic, strength: strength)
        }
    }

    private func warmUp() {
        guard isSupported else { return }
        try? ready().start()
    }

    private func stop() {
        engine?.stop()
        engine = nil
    }

    private func start(_ haptic: Haptic, strength: Float) throws {
        let engine = try ready()
        try engine.start()
        try engine.makePlayer(with: haptic.pattern(strength: strength)).start(atTime: CHHapticTimeImmediate)
    }

    private func ready() throws -> CHHapticEngine {
        if let engine { return engine }
        let engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        self.engine = engine
        return engine
    }
}
