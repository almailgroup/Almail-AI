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

/// How strongly haptics are felt.
enum HapticLevel: String, CaseIterable, Identifiable {
    case off, soft, strong

    var id: Self { self }
    var strength: Float {
        switch self {
        case .off: 0
        case .soft: 0.5
        case .strong: 1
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
    var backdrop: Backdrop { didSet { defaults.set(backdrop.rawValue, forKey: "backdrop") } }
    /// Aurora's color.
    var tint: Tint { didSet { defaults.set(Int(tint.rawValue), forKey: "tint") } }
    var haptics: HapticLevel { didSet { defaults.set(haptics.rawValue, forKey: "hapticLevel") } }
    var links: LinkPlace { didSet { defaults.set(links.rawValue, forKey: "links") } }
    /// "en", "ar" or another language. Nil follows the app's language.
    var voiceLanguage: String? { didSet { defaults.set(voiceLanguage, forKey: "voiceLanguage") } }
    /// Whether the person has agreed to send messages to Google's Gemini.
    var hasAgreed: Bool { didSet { defaults.set(hasAgreed, forKey: "hasAgreed") } }

    /// A random number for this device. It says nothing about the person.
    let visitor: String

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = defaults.string(forKey: "theme").flatMap(Theme.init) ?? .dark
        instructions = defaults.string(forKey: "instructions") ?? ""
        movingBackground = defaults.object(forKey: "movingBackground") == nil || defaults.bool(forKey: "movingBackground")
        backdrop = defaults.string(forKey: "backdrop").flatMap(Backdrop.init) ?? .aurora
        tint = (defaults.object(forKey: "tint") as? Int).flatMap(UInt32.init(exactly:)).map { Tint(rawValue: $0) } ?? .pine
        // Before there were levels, haptics were on or off.
        let wasOff = defaults.object(forKey: "haptics") != nil && !defaults.bool(forKey: "haptics")
        haptics = defaults.string(forKey: "hapticLevel").flatMap(HapticLevel.init) ?? (wasOff ? .off : .strong)
        links = defaults.string(forKey: "links").flatMap(LinkPlace.init) ?? .app
        voiceLanguage = defaults.string(forKey: "voiceLanguage")
        hasAgreed = defaults.bool(forKey: "hasAgreed")
        visitor = defaults.string(forKey: "visitor") ?? UUID().uuidString.lowercased()
        defaults.set(visitor, forKey: "visitor")
    }

    /// The colors in use.
    @MainActor var palette: Palette { backdrop.palette(tint: tint) }
}
