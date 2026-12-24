import SwiftUI

/// Slow clouds of teal, blue and purple behind everything.
///
/// It holds still for Reduce Motion, in Low Power Mode, while the app is in the
/// background and when turned off, and isn't drawn at all with Reduce Transparency.
struct Aurora: View {
    /// Quieter behind a conversation, so the words stand out.
    var isDimmed: Bool

    @Environment(AppSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.scenePhase) private var scenePhase
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        ZStack {
            Color.page
            if !reduceTransparency {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { context in
                    AuroraMesh(time: isStill ? 40 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000), isDark: colorScheme == .dark)
                }
                .opacity(isDimmed ? 0.45 : 1)
                .animation(.easeInOut(duration: 1.2), value: isDimmed)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    private var isStill: Bool {
        reduceMotion || isLowPower || scenePhase != .active || !settings.movingBackground
    }
}

private struct AuroraMesh: View {
    var time: Double
    var isDark: Bool

    private static let side = 4
    /// Teal, blue and purple over near-black, as on the website. Zero is no light.
    private static let teal = SIMD3(0.04, 0.36, 0.36), blue = SIMD3(0.04, 0.22, 0.48), purple = SIMD3(0.25, 0.14, 0.50)

    var body: some View {
        MeshGradient(width: Self.side, height: Self.side, points: points, colors: colors, smoothsColors: true)
    }

    /// The edges stay in place, and the points inside wander.
    private var points: [SIMD2<Float>] {
        (0..<Self.side * Self.side).map { index in
            let (row, column) = (index / Self.side, index % Self.side)
            var x = Double(column) / 3, y = Double(row) / 3
            let seed = Double(index) * 1.7
            if (1...2).contains(column) { x += 0.11 * sin(time * 0.11 + seed) }
            if (1...2).contains(row) { y += 0.11 * cos(time * 0.09 + seed * 1.3) }
            return SIMD2(Float(x), Float(y))
        }
    }

    private var colors: [Color] {
        (0..<Self.side * Self.side).map { index in
            let seed = Double(index)
            // Brightness and colour drift at different speeds, so it never repeats.
            let glow = pow(0.5 + 0.5 * sin(time * 0.13 + seed * 2.4), 1.6)
            let hue = 0.5 + 0.5 * sin(time * 0.07 + seed * 1.1)
            let violet = max(0, sin(time * 0.05 + seed * 0.9))
            var light = Self.teal * hue + Self.blue * (1 - hue)
            light = (light * (1 - violet) + Self.purple * violet) * glow
            if isDark {
                return Color(red: 0.027 + light.x, green: 0.031 + light.y, blue: 0.043 + light.z)
            }
            let peak = light.max()
            let pale = SIMD3(repeating: 1) - (SIMD3(repeating: peak * 1.12) - light) * 0.6
            return Color(red: pale.x, green: pale.y, blue: pale.z)
        }
    }
}
