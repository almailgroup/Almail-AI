import CoreHaptics

/// The moments that can be felt. Each has a feel of its own.
enum Haptic: CaseIterable {
    /// Buttons and choices.
    case tap, on, off, think, lift, fresh
    case sidebarOpened, sidebarClosed, halfway
    case send, replyStarted, typing, replyEnded, stop, error
    case copy, pin, attach, delete, undo
    case listening, heard

    var beats: [Beat] {
        switch self {
        case .tap: [.tap(0, 0.4, sharp: 0.5)]
        case .on: [.tap(0, 0.3, sharp: 0.3), .tap(0.08, 0.65, sharp: 0.6)]
        case .off: [.tap(0, 0.5, sharp: 0.5), .tap(0.08, 0.25, sharp: 0.2)]
        // Sparks, one after another.
        case .think: [.tap(0, 0.2, sharp: 0.3), .tap(0.07, 0.35, sharp: 0.45), .tap(0.14, 0.5, sharp: 0.6), .tap(0.21, 0.8, sharp: 0.8)]
        case .lift: [.hum(0, for: 0.1, from: 0.1, to: 0.35, sharp: 0.2), .tap(0.11, 0.4, sharp: 0.4)]
        case .fresh: [.tap(0, 0.55, sharp: 0.9), .tap(0.1, 0.3, sharp: 0.6)]
        // Slides out and settles, or slides back and shuts.
        case .sidebarOpened: [.hum(0, for: 0.2, from: 0.05, to: 0.45, sharp: 0.1), .tap(0.21, 0.6, sharp: 0.2)]
        case .sidebarClosed: [.hum(0, for: 0.16, from: 0.4, to: 0.05, sharp: 0.1), .tap(0.17, 0.5, sharp: 0.6)]
        case .halfway: [.tap(0, 0.5, sharp: 0.8)]
        // Winds up, then lets go.
        case .send: [.hum(0, for: 0.09, from: 0.15, to: 0.6, sharp: 0.3), .tap(0.1, 1, sharp: 0.5)]
        case .replyStarted: [.tap(0, 0.5, sharp: 0.1), .tap(0.12, 0.35, sharp: 0.1)]
        case .typing: [.tap(0, 0.25, sharp: 0.35)]
        case .replyEnded: [.tap(0, 0.45, sharp: 0.3), .tap(0.11, 0.8, sharp: 0.6)]
        case .stop: [.tap(0, 1, sharp: 1)]
        case .error: [.tap(0, 0.9, sharp: 0.8), .tap(0.09, 0.9, sharp: 0.8), .tap(0.18, 0.6, sharp: 0.7)]
        case .copy: [.tap(0, 0.5, sharp: 1), .tap(0.06, 0.4, sharp: 1)]
        case .pin: [.tap(0, 0.95, sharp: 0.8), .hum(0.02, for: 0.08, from: 0.4, to: 0, sharp: 0.1)]
        case .attach: [.tap(0, 0.3, sharp: 0.2), .tap(0.09, 0.7, sharp: 0.4)]
        // A thud that fades, and the same thing backwards.
        case .delete: [.tap(0, 1, sharp: 0.2), .hum(0.03, for: 0.28, from: 0.6, to: 0, sharp: 0)]
        case .undo: [.hum(0, for: 0.2, from: 0, to: 0.5, sharp: 0.1), .tap(0.21, 0.75, sharp: 0.5)]
        case .listening: [.hum(0, for: 0.18, from: 0.1, to: 0.6, sharp: 0.4)]
        case .heard: [.hum(0, for: 0.18, from: 0.6, to: 0.05, sharp: 0.4)]
        }
    }

    /// One part of a haptic: a tap, or a hum that grows or fades. Strength and sharpness go from 0 to 1.
    struct Beat: Hashable {
        var start: Double
        var length: Double
        var from: Float
        var to: Float
        var sharpness: Float

        static func tap(_ start: Double, _ strength: Float, sharp: Float) -> Beat {
            Beat(start: start, length: 0, from: strength, to: strength, sharpness: sharp)
        }

        static func hum(_ start: Double, for length: Double, from: Float, to: Float, sharp: Float) -> Beat {
            Beat(start: start, length: length, from: from, to: to, sharpness: sharp)
        }
    }

    fileprivate func pattern() throws -> CHHapticPattern {
        var events: [CHHapticEvent] = []
        var curves: [CHHapticParameterCurve] = []
        for beat in beats {
            let isHum = beat.length > 0
            let parameters = [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: isHum ? 1 : beat.from),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: beat.sharpness),
            ]
            events.append(CHHapticEvent(eventType: isHum ? .hapticContinuous : .hapticTransient, parameters: parameters, relativeTime: beat.start, duration: beat.length))
            if isHum {
                // Back to full strength at the end, for the tap that may follow.
                let points = [(0, beat.from), (beat.length, beat.to), (beat.length + 0.005, 1)]
                curves.append(CHHapticParameterCurve(
                    parameterID: .hapticIntensityControl,
                    controlPoints: points.map { CHHapticParameterCurve.ControlPoint(relativeTime: $0.0, value: $0.1) },
                    relativeTime: beat.start))
            }
        }
        return try CHHapticPattern(events: events, parameterCurves: curves)
    }
}

/// Plays haptics away from the main thread. Devices without them, such as iPads, stay still.
actor HapticPlayer {
    static let shared = HapticPlayer()

    private let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?

    func play(_ haptic: Haptic) {
        guard isSupported else { return }
        do {
            try start(haptic)
        } catch {
            // iOS may have taken the engine away, so this tries once more with a new one.
            engine = nil
            try? start(haptic)
        }
    }

    private func start(_ haptic: Haptic) throws {
        let engine = try self.engine ?? makeEngine()
        self.engine = engine
        try engine.start()
        try engine.makePlayer(with: haptic.pattern()).start(atTime: CHHapticTimeImmediate)
    }

    private func makeEngine() throws -> CHHapticEngine {
        let engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        // Rests when nothing plays, to save the battery.
        engine.isAutoShutdownEnabled = true
        return engine
    }
}
