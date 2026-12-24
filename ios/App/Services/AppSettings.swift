import SwiftUI

enum Theme: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// What the person has chosen. Kept on the device.
@MainActor @Observable
final class AppSettings {
    @ObservationIgnored private let defaults: UserDefaults

    var theme: Theme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    var instructions: String { didSet { defaults.set(instructions, forKey: "instructions") } }
    var movingBackground: Bool { didSet { defaults.set(movingBackground, forKey: "movingBackground") } }
    var haptics: Bool { didSet { defaults.set(haptics, forKey: "haptics") } }
    /// "en", "ar" or another language. Nil follows the app's language.
    var voiceLanguage: String? { didSet { defaults.set(voiceLanguage, forKey: "voiceLanguage") } }
    /// Whether the person has agreed to send messages to Google's Gemini.
    var hasAgreed: Bool { didSet { defaults.set(hasAgreed, forKey: "hasAgreed") } }

    /// A random number for this device. It says nothing about the person.
    let visitor: String

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = defaults.string(forKey: "theme").flatMap(Theme.init) ?? .system
        instructions = defaults.string(forKey: "instructions") ?? ""
        movingBackground = defaults.object(forKey: "movingBackground") == nil || defaults.bool(forKey: "movingBackground")
        haptics = defaults.object(forKey: "haptics") == nil || defaults.bool(forKey: "haptics")
        voiceLanguage = defaults.string(forKey: "voiceLanguage")
        hasAgreed = defaults.bool(forKey: "hasAgreed")
        visitor = defaults.string(forKey: "visitor") ?? UUID().uuidString.lowercased()
        defaults.set(visitor, forKey: "visitor")
    }
}
