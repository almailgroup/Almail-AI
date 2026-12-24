import SwiftUI

/// The moments that can be felt.
enum Haptic {
    case send, replyStarted, replyEnded, stop, error, copy, toggle, pin, delete

    var feedback: SensoryFeedback {
        switch self {
        case .send: .impact(weight: .medium, intensity: 0.8)
        case .replyStarted: .impact(flexibility: .soft, intensity: 0.6)
        case .replyEnded: .success
        case .stop: .impact(flexibility: .rigid)
        case .error: .error
        case .copy: .impact(weight: .light)
        case .toggle: .selection
        case .pin: .impact(flexibility: .solid, intensity: 0.7)
        case .delete: .warning
        }
    }
}

/// Wraps a haptic so that the same one can play twice in a row.
struct HapticEvent: Equatable {
    let id = UUID()
    let haptic: Haptic

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}
