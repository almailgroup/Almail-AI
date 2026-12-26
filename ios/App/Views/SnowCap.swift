import SwiftUI

extension View {
    /// Lets snow lie along the top of a rounded box, if the background is a snowy one.
    /// It settles slowly on something new. A preview says which background it shows.
    func snow(on radius: CGFloat, depth: CGFloat, seed: Int, isNew: Bool = false, in backdrop: Backdrop? = nil) -> some View {
        modifier(Snow(radius: radius, depth: depth, seed: seed, isNew: isNew, backdrop: backdrop))
    }
}

private struct Snow: ViewModifier {
    var radius: CGFloat
    var depth: CGFloat
    var seed: Int
    var isNew: Bool
    var backdrop: Backdrop?
    @Environment(AppSettings.self) private var settings
    @State private var amount: CGFloat = 0

    func body(content: Content) -> some View {
        content.overlay {
            if (backdrop ?? settings.backdrop).isSnowy {
                SnowCap(radius: radius, depth: depth, seed: Double(seed % 1000), amount: amount)
                    .fill(LinearGradient(colors: [.white, .white, Color(red: 0.81, green: 0.9, blue: 0.92)], startPoint: .top, endPoint: .init(x: 0.5, y: 0.3)))
                    // A blurred shadow would be worked out again at every step of a scroll.
                    .background {
                        SnowCap(radius: radius, depth: depth, seed: Double(seed % 1000), amount: amount).fill(.black.opacity(0.16)).offset(y: 1.5)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                    .onAppear {
                        if isNew { withAnimation(.easeOut(duration: 2.2).delay(0.5)) { amount = 1 } } else { amount = 1 }
                    }
            }
        }
    }
}

/// A lumpy strip that follows the top edge of a rounded box, thinner towards the ends.
private struct SnowCap: Shape {
    var radius: CGFloat
    var depth: CGFloat
    var seed: Double
    var amount: CGFloat

    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = min(radius, rect.height / 2, rect.width / 2)
        let start = radius * 0.28, length = rect.width - start * 2
        guard length > 0, amount > 0 else { return Path() }
        let count = max(24, Int(rect.width / 3))
        var top: [CGPoint] = [], bottom: [CGPoint] = []
        for index in 0...count {
            let x = start + length * CGFloat(index) / CGFloat(count)
            let past = max(radius - x, x - (rect.width - radius), 0)
            let edge = radius - (radius * radius - past * past).squareRoot()
            let nearness = min(1, CGFloat(min(index, count - index)) / CGFloat(count) * length / (radius * 0.9))
            let thick = depth * amount * sin(nearness * .pi / 2)
            let drip = Self.lumps(x / 11, seed + 5)
            top.append(CGPoint(x: rect.minX + x, y: rect.minY + edge - thick * (0.62 + 0.55 * Self.lumps(x / 19, seed))))
            bottom.append(CGPoint(x: rect.minX + x, y: rect.minY + edge + thick * (0.12 + 0.95 * drip * drip)))
        }
        var path = Path()
        path.addLines(top + bottom.reversed())
        path.closeSubpath()
        return path
    }

    /// Goes up and down smoothly between 0 and 1, always in the same way for the same seed.
    private static func lumps(_ x: Double, _ seed: Double) -> Double {
        func random(_ step: Double) -> Double {
            let value = sin(step * 127.1 + seed * 311.7) * 43758.5453
            return value - value.rounded(.down)
        }
        let step = x.rounded(.down), part = x - step
        let blend = part * part * (3 - 2 * part)
        return random(step) * (1 - blend) + random(step + 1) * blend
    }
}
