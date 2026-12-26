import SwiftUI

/// The moving pictures to choose from. Each brings colors of its own.
enum Backdrop: String, CaseIterable, Identifiable {
    case aurora, christmas, stars, ocean, desert, fireflies, rose, plain

    var id: Self { self }

    var name: LocalizedStringKey {
        switch self {
        case .aurora: "Aurora"
        case .christmas: "Christmas"
        case .stars: "Night sky"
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
        case .christmas: Palette(brand: 0xC8102E, bubble: 0xA50E24, highlight: (0x016A61, 0x8FE0D2), card: 0x014D45)
        case .stars: Palette(brand: 0x4B4FD9, bubble: 0x3A3DA8, highlight: (0x4246C4, 0xA5A8FF))
        case .ocean: Palette(brand: 0x0A6EBD, bubble: 0x0B4F8A, highlight: (0x085A9C, 0x6CC0F5))
        case .desert: Palette(brand: 0xB4531F, bubble: 0x8A3F17, highlight: (0x9A4415, 0xF2A86B))
        case .fireflies: Palette(brand: 0x4F7A1E, bubble: 0x3B5C17, highlight: (0x45691A, 0xC5DB6A))
        case .rose: Palette(brand: 0xC23B6E, bubble: 0x8F2850, highlight: (0xA82E5C, 0xF5A3C0))
        }
    }

    /// Snow settles on what you write.
    var isSnowy: Bool { self == .christmas }

    /// How clearly it shows behind a conversation, and while a reply is written.
    var quiet: (reading: Float, replying: Float) {
        switch self {
        case .aurora, .rose, .plain: (0.4, 0.62)
        // Its replies have a card of their own to stand on.
        case .christmas: (0.8, 0.95)
        case .stars, .ocean, .desert, .fireflies: (0.5, 0.65)
        }
    }

    /// How much faster it moves while a reply is written.
    var haste: Float { [.aurora, .rose].contains(self) ? 2 : 1.3 }

    /// Dots drawn per point. Soft ones need fewer, which saves the battery.
    var density: CGFloat { [.aurora, .rose].contains(self) ? 0.75 : 1.5 }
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
