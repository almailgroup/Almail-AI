import SwiftUI

/// The small movements used all over the app.
extension Animation {
    static let quick = Animation.spring(duration: 0.3, bounce: 0.15)
    static let smooth = Animation.spring(duration: 0.45, bounce: 0.1)
}

/// Shrinks a little under the finger.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.9
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(!isEnabled ? 0.35 : configuration.isPressed ? 0.7 : 1)
            .animation(.quick, value: configuration.isPressed)
    }
}

/// Rises and fades into place the first time it shows up.
private struct Entrance: ViewModifier {
    var isOn: Bool
    var delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasArrived = false

    func body(content: Content) -> some View {
        let isWaiting = isOn && !hasArrived
        content
            .opacity(isWaiting ? 0 : 1)
            .offset(y: isWaiting && !reduceMotion ? 18 : 0)
            .onAppear { withAnimation(.spring(duration: 0.55, bounce: 0.2).delay(delay)) { hasArrived = true } }
    }
}

extension View {
    func entrance(when isOn: Bool = true, delay: Double = 0) -> some View {
        modifier(Entrance(isOn: isOn, delay: delay))
    }
}

/// Words with light passing through them, for something being worked on.
struct ShimmeringText: View {
    var text: String
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let progress = reduceMotion ? 0.5 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.9) / 1.9
            // From just before the first letter to just after the last.
            let middle = (direction == .rightToLeft ? 1 - progress : progress) * 2 - 0.5
            Text(text).foregroundStyle(
                LinearGradient(
                    colors: [.primary.opacity(0.45), .primary, .primary.opacity(0.45)],
                    startPoint: UnitPoint(x: middle - 0.4, y: 0.5), endPoint: UnitPoint(x: middle + 0.4, y: 0.5)))
        }
    }
}

/// A drop of color that swirls while a reply is on its way.
struct Orb: View {
    /// Adds sparks that circle around it, for work that takes longer.
    var isDeep = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // In the colors of the background.
        let brand = Color.brand
        let colors: [Color] = [Color.white.mix(with: brand, by: 0.2), Color.highlight, brand.mix(with: .black, by: 0.6)]
        return TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000) * (reduceMotion ? 0.35 : 1)
            ZStack {
                Canvas { canvas, size in Self.swirl(canvas, size: size, time: time, base: brand, colors: colors) }
                    .frame(width: 18, height: 18)
                    .scaleEffect(1 + 0.1 * sin(time * 3.2))
                    .shadow(color: brand.opacity(0.7), radius: 5 + 2 * sin(time * 3.2))
                if isDeep {
                    ForEach(0..<3) { index in
                        let angle = time * 2.4 + Double(index) * 2.1
                        Circle()
                            .fill(Color.highlight)
                            .frame(width: 4, height: 4)
                            .scaleEffect(0.7 + 0.4 * sin(angle))
                            .offset(x: 15 * cos(angle), y: 15 * sin(angle))
                    }
                }
            }
        }
        .frame(width: isDeep ? 36 : 18, height: isDeep ? 36 : 18)
        .accessibilityHidden(true)
    }

    private static func swirl(_ canvas: GraphicsContext, size: CGSize, time: Double, base: Color, colors: [Color]) {
        var canvas = canvas
        let square = Path(CGRect(origin: .zero, size: size))
        canvas.clip(to: Path(ellipseIn: CGRect(origin: .zero, size: size)))
        canvas.fill(square, with: .color(base))
        for (index, color) in colors.enumerated() {
            let angle = time * (1.5 + Double(index) * 0.45) + Double(index) * 2.1
            let center = CGPoint(x: size.width * (0.5 + 0.3 * cos(angle)), y: size.height * (0.5 + 0.3 * sin(angle * 1.2)))
            let gradient = Gradient(colors: [color.opacity(0.95), color.opacity(0)])
            canvas.fill(square, with: .radialGradient(gradient, center: center, startRadius: 0, endRadius: size.width * 0.55))
        }
    }
}

/// Runs around the stop button while a reply is written.
struct SpinningArc: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Circle()
                .trim(from: 0, to: 0.28)
                .stroke(Color.highlight, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.radians(time * (reduceMotion ? 1 : 4)))
                .padding(-3)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: Typing

extension EnvironmentValues {
    /// Whether this is the end of a reply that is still being typed.
    @Entry var isArriving = false
}

/// Text with a dot after its last letter while it's being typed.
struct ArrivingText: View {
    var text: AttributedString
    @Environment(\.isArriving) private var isArriving
    @Environment(\.layoutDirection) private var direction

    init(_ text: AttributedString) { self.text = text }

    var body: some View {
        if isArriving {
            Text(text).textRenderer(TypingRenderer(isRightToLeft: direction == .rightToLeft, color: .highlight)).textSelection(.disabled)
        } else {
            Text(text)
        }
    }
}

private struct TypingRenderer: TextRenderer {
    var isRightToLeft: Bool
    var color: Color

    /// Room for the dot when a line is full.
    var displayPadding: EdgeInsets { EdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
        guard let line = layout.last else { return }
        let bounds = line.typographicBounds
        let rect = bounds.rect
        let size = bounds.ascent * 0.72
        let x = isRightToLeft ? rect.minX - 5 - size : rect.maxX + 5
        let dot = CGRect(x: x, y: rect.minY + bounds.ascent * 0.62 - size / 2, width: size, height: size)
        context.fill(Path(ellipseIn: dot), with: .color(color))
    }
}

/// A plus with round ends, as tall and as bold as the microphone.
struct PlusIcon: View {
    private struct Outline: Shape {
        func path(in rect: CGRect) -> Path {
            // On a grid of 64 by 64, with the microphone's line of 7.
            let scale = min(rect.width, rect.height) / 64
            var path = Path()
            path.move(to: CGPoint(x: 3.5, y: 32))
            path.addLine(to: CGPoint(x: 60.5, y: 32))
            path.move(to: CGPoint(x: 32, y: 3.5))
            path.addLine(to: CGPoint(x: 32, y: 60.5))
            return path.strokedPath(StrokeStyle(lineWidth: 7, lineCap: .round))
                .applying(CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: scale, y: scale).translatedBy(x: -32, y: -32))
        }
    }

    var body: some View {
        Outline().aspectRatio(1, contentMode: .fit)
    }
}

/// The microphone: a rounded outline on a short stem.
struct MicrophoneIcon: View {
    private struct Outline: Shape {
        func path(in rect: CGRect) -> Path {
            // Traced on a grid of 50 by 64.
            var path = Path()
            path.addRoundedRect(in: CGRect(x: 14.6, y: 3.5, width: 20.8, height: 35), cornerSize: CGSize(width: 10.4, height: 10.4), style: .circular)
            path.move(to: CGPoint(x: 3.5, y: 28.5))
            path.addCurve(to: CGPoint(x: 25, y: 49.5), control1: CGPoint(x: 3.5, y: 40.6), control2: CGPoint(x: 13, y: 49.5))
            path.addCurve(to: CGPoint(x: 46.5, y: 28.5), control1: CGPoint(x: 37, y: 49.5), control2: CGPoint(x: 46.5, y: 40.6))
            path.move(to: CGPoint(x: 25, y: 49.5))
            path.addLine(to: CGPoint(x: 25, y: 60.5))
            let scale = min(rect.width / 50, rect.height / 64)
            return path.strokedPath(StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                .applying(CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: scale, y: scale).translatedBy(x: -25, y: -32))
        }
    }

    var body: some View {
        Outline().aspectRatio(50 / 64, contentMode: .fit)
    }
}

/// Two lines, the second one shorter.
struct MenuIcon: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Capsule().frame(width: 19, height: 2.2)
            Capsule().frame(width: 12, height: 2.2)
        }
    }
}

/// Rings that spread from the microphone while it listens.
struct ListeningRings: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<2) { index in
                    let progress = reduceMotion ? 0.4 : (time / 1.7 + Double(index) / 2).truncatingRemainder(dividingBy: 1)
                    Circle().stroke(Color.highlight, lineWidth: 1.5).scaleEffect(0.55 + 0.45 * progress).opacity(1 - progress)
                }
            }
        }
        .frame(width: 44, height: 44)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
