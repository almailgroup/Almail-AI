import SwiftUI

/// The moving pictures to choose from. Each brings colors of its own.
enum Backdrop: String, CaseIterable, Identifiable {
    case aurora, kuwait, christmas, stars, rain, ocean, desert, fireflies, rose, plain

    var id: Self { self }

    var name: LocalizedStringKey {
        switch self {
        case .aurora: "Aurora"
        case .kuwait: "Kuwait City"
        case .christmas: "Christmas"
        case .stars: "Night sky"
        case .rain: "Rain"
        case .ocean: "Ocean"
        case .desert: "Desert"
        case .fireflies: "Forest"
        case .rose: "Rose"
        case .plain: "Plain"
        }
    }

    var palette: Palette {
        switch self {
        case .aurora, .plain: Palette(brand: 0x01796F, bubble: 0x01564F, highlight: (0x016A61, 0x45B5A7))
        case .kuwait: Palette(brand: 0x0E7898, bubble: 0x0B5872, highlight: (0x0B6480, 0x74D2E8))
        case .christmas: Palette(brand: 0xC8102E, bubble: 0xA50E24, highlight: (0x016A61, 0x8FE0D2), card: 0x014D45)
        case .stars: Palette(brand: 0x4B4FD9, bubble: 0x3A3DA8, highlight: (0x4246C4, 0xA5A8FF))
        case .rain: Palette(brand: 0x3F6BA0, bubble: 0x2E4D78, highlight: (0x355E90, 0xF4BC78))
        case .ocean: Palette(brand: 0x0A6EBD, bubble: 0x0B4F8A, highlight: (0x085A9C, 0x6CC0F5))
        case .desert: Palette(brand: 0xB4531F, bubble: 0x8A3F17, highlight: (0x9A4415, 0xF2A86B))
        case .fireflies: Palette(brand: 0x4F7A1E, bubble: 0x3B5C17, highlight: (0x45691A, 0xC5DB6A))
        case .rose: Palette(brand: 0xC23B6E, bubble: 0x8F2850, highlight: (0xA82E5C, 0xF5A3C0))
        }
    }

    /// Snow settles on what you write.
    var isSnowy: Bool { self == .christmas }

    enum Mood { case home, reading, replying }

    /// How clearly it shows. Quieter behind a conversation, so the words stand out, and it wakes up while a reply is written.
    func strength(_ mood: Mood) -> Float {
        let (home, reading, replying): (Float, Float, Float) = switch self {
        case .aurora, .plain: (1, 0.5, 0.75)
        // Its replies have a card of their own to stand on.
        case .christmas: (1, 0.8, 0.95)
        // All those windows and drops.
        case .kuwait, .rain: (0.88, 0.45, 0.6)
        case .stars, .ocean, .desert, .fireflies, .rose: (1, 0.5, 0.65)
        }
        return switch mood {
        case .home: home
        case .reading: reading
        case .replying: replying
        }
    }

    /// How much faster it moves while a reply is written.
    var haste: Float { self == .aurora ? 2 : 1.3 }

    /// Dots drawn per point. Soft ones need fewer, which saves the battery.
    var density: CGFloat {
        switch self {
        case .aurora, .rain, .fireflies, .rose: 1.25
        default: 1.5
        }
    }
}

struct Palette {
    /// Buttons.
    var brand: Color
    /// Behind your messages.
    var bubble: Color
    /// Links and small symbols.
    var highlight: Color
    /// Behind replies, for backgrounds that are too busy to write on.
    var card: Color?

    init(brand: UInt32, bubble: UInt32, highlight: (light: UInt32, dark: UInt32), card: UInt32? = nil) {
        self.brand = .shades(brand, brand)
        self.bubble = .shades(brand, bubble)
        self.highlight = .shades(highlight.light, highlight.dark)
        self.card = card.map { .shades($0, $0) }
    }
}

extension Color {
    /// The logo's green stays the same whatever the background.
    static let pine = shades(0x016A61, 0x45B5A7)

    // These follow the chosen background, and views that use them are drawn again when it changes.
    @MainActor static var brand: Color { ChatStore.shared.settings.backdrop.palette.brand }
    @MainActor static var bubble: Color { ChatStore.shared.settings.backdrop.palette.bubble }
    @MainActor static var highlight: Color { ChatStore.shared.settings.backdrop.palette.highlight }

    /// One color for light mode and one for dark mode, such as 0x01796F.
    fileprivate static func shades(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { @Sendable traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}
