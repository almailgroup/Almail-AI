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

/// A drop of the aurora that swirls while a reply is on its way.
struct Orb: View {
    /// Adds sparks that circle around it, for work that takes longer.
    var isDeep = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let colors = [Color(red: 0.75, green: 1, blue: 0.95), Color(red: 0.2, green: 0.85, blue: 0.76), Color(red: 0, green: 0.2, blue: 0.18)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000) * (reduceMotion ? 0.35 : 1)
            ZStack {
                Canvas { canvas, size in Self.swirl(canvas, size: size, time: time) }
                    .frame(width: 18, height: 18)
                    .scaleEffect(1 + 0.1 * sin(time * 3.2))
                    .shadow(color: .accentColor.opacity(0.7), radius: 5 + 2 * sin(time * 3.2))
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

    private static func swirl(_ canvas: GraphicsContext, size: CGSize, time: Double) {
        var canvas = canvas
        let square = Path(CGRect(origin: .zero, size: size))
        canvas.clip(to: Path(ellipseIn: CGRect(origin: .zero, size: size)))
        canvas.fill(square, with: .color(.accentColor))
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

// MARK: Words that fade in

extension EnvironmentValues {
    /// Whether this is the end of a reply that is still being written.
    @Entry var isArriving = false
}

/// Text whose newest words fade in as they arrive.
struct ArrivingText: View {
    var text: AttributedString
    @Environment(\.isArriving) private var isArriving
    @State private var shown = 0.0

    init(_ text: AttributedString) { self.text = text }

    var body: some View {
        if isArriving {
            Text(text)
                .textRenderer(ArrivingRenderer(shown: shown))
                .textSelection(.disabled)
                .onChange(of: text.characters.count, initial: true) { _, count in
                    withAnimation(.linear(duration: 0.6)) { shown = Double(count) + ArrivingRenderer.edge }
                }
        } else {
            Text(text)
        }
    }
}

private struct ArrivingRenderer: TextRenderer {
    /// How many characters the fade covers.
    static let edge = 16.0
    var shown: Double

    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var position = 0.0
        for line in layout {
            let length = Double(line.reduce(0) { $0 + $1.count })
            if position + length + Self.edge <= shown {
                context.draw(line)
                position += length
                continue
            }
            // Right-to-left lines are written from the other end.
            let slices = line.flatMap { Array($0) }
            let isRightToLeft = line.first?.layoutDirection == .rightToLeft
            for slice in isRightToLeft ? slices.reversed() : slices {
                var copy = context
                copy.opacity = min(max((shown - position) / Self.edge, 0), 1)
                copy.draw(slice)
                position += 1
            }
        }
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
