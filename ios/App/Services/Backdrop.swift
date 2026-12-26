import SwiftUI

/// The moving pictures to choose from. Each brings colors of its own.
enum Backdrop: String, CaseIterable, Identifiable {
    case aurora, lights, kuwait, christmas, stars, rain, ocean, desert, fireflies, rose, plain

    var id: Self { self }

    var name: LocalizedStringKey {
        switch self {
        case .aurora: "Aurora"
        case .lights: "Northern Lights"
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

    /// Colors that go with it. Aurora's are made from the color that was chosen for it.
    @MainActor func palette(tint: Tint) -> Palette {
        switch self {
        case .aurora: tint.palette
        case .lights, .plain: Palette(brand: 0x01796F, bubble: 0x01564F, highlight: (0x016A61, 0x45B5A7))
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

    /// Whether it's a picture that moves, instead of being drawn from nothing.
    var isPicture: Bool { ![.aurora, .lights, .plain].contains(self) }

    /// Where its picture is kept.
    func picture(isLight: Bool) -> URL? {
        isPicture ? Bundle.main.url(forResource: "\(rawValue)-\(isLight ? "light" : "dark")", withExtension: "jpg") : nil
    }

    /// Snow settles on what you write.
    var isSnowy: Bool { self == .christmas }

    enum Mood { case home, reading, replying }

    /// How clearly it shows. Quieter behind a conversation, so the words stand out, and it wakes up while a reply is written.
    func strength(_ mood: Mood) -> Float {
        let (home, reading, replying): (Float, Float, Float) = switch self {
        case .aurora, .plain: (1, 0.4, 0.62)
        case .lights: (1, 0.5, 0.75)
        // Its replies have a card of their own to stand on.
        case .christmas: (1, 0.8, 0.95)
        case .kuwait, .stars, .rain, .ocean, .desert, .fireflies, .rose: (1, 0.45, 0.6)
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
        case .aurora: 0.75
        case .lights: 1.25
        // Mist and petals are soft, so they need fewer dots.
        case .fireflies, .rose: 1.5
        default: 2
        }
    }
}

/// A color for Aurora.
struct Tint: Hashable, RawRepresentable {
    /// Such as 0x01796F.
    var rawValue: UInt32

    static let pine = Tint(rawValue: 0x01796F)

    struct Choice: Identifiable {
        var name: LocalizedStringKey
        var tint: Tint
        var id: UInt32 { tint.rawValue }

        init(_ name: LocalizedStringKey, _ hex: UInt32) {
            self.name = name
            tint = Tint(rawValue: hex)
        }
    }

    @MainActor static let choices = [
        Choice("Pine green", 0x01796F), Choice("Blue", 0x0A63B8), Choice("Purple", 0x5B45C9), Choice("Pink", 0xB02D76),
        Choice("Red", 0xAE1F33), Choice("Orange", 0xB8541A), Choice("Gold", 0x97740F), Choice("Silver", 0x6A7681),
    ]

    init(rawValue: UInt32) { self.rawValue = rawValue }

    init(_ color: Color, in environment: EnvironmentValues) {
        let c = color.resolve(in: environment)
        func byte(_ part: Float) -> UInt32 { UInt32((min(max(part, 0), 1) * 255).rounded()) }
        self.init(rawValue: byte(c.red) << 16 | byte(c.green) << 8 | byte(c.blue))
    }

    var color: Color { .shades(rawValue, rawValue) }
    var parts: SIMD3<Float> { SIMD3(Float(rawValue >> 16 & 0xFF), Float(rawValue >> 8 & 0xFF), Float(rawValue & 0xFF)) / 255 }

    /// The color as it's drawn. A very bright one is toned down, so white words can still be read on it.
    var glow: SIMD3<Float> { Self.darkened(parts, until: 4.6) }

    @MainActor private static var palettes: [Tint: Palette] = [:]

    @MainActor var palette: Palette {
        if let palette = Self.palettes[self] { return palette }
        let brand = glow
        let palette = Palette(
            brand: Self.hex(brand), bubble: Self.hex(brand * 0.72),
            highlight: (Self.hex(Self.darkened(parts, until: 6)), Self.hex(Self.lightened(parts, until: 8))))
        Self.palettes[self] = palette
        return palette
    }

    /// Darker, until white stands out this well on it.
    private static func darkened(_ color: SIMD3<Float>, until contrast: Float) -> SIMD3<Float> {
        var color = color
        while 1.05 / (luminance(color) + 0.05) < contrast { color *= 0.96 }
        return color
    }

    /// Lighter, until it stands out this well on black.
    private static func lightened(_ color: SIMD3<Float>, until contrast: Float) -> SIMD3<Float> {
        var color = color
        while (luminance(color) + 0.05) / 0.05 < contrast { color += (1 - color) * 0.06 }
        return color
    }

    private static func luminance(_ color: SIMD3<Float>) -> Float {
        func linear(_ part: Float) -> Float { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.x) + 0.7152 * linear(color.y) + 0.0722 * linear(color.z)
    }

    private static func hex(_ color: SIMD3<Float>) -> UInt32 {
        let c = (color * 255).rounded(.toNearestOrAwayFromZero)
        return UInt32(c.x) << 16 | UInt32(c.y) << 8 | UInt32(c.z)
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
    @MainActor static var brand: Color { ChatStore.shared.settings.palette.brand }
    @MainActor static var bubble: Color { ChatStore.shared.settings.palette.bubble }
    @MainActor static var highlight: Color { ChatStore.shared.settings.palette.highlight }

    /// One color for light mode and one for dark mode, such as 0x01796F.
    fileprivate static func shades(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { @Sendable traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}
