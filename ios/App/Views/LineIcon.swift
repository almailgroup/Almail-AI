import SwiftUI

/// The app's own icons. All are drawn on a grid of 24 with the same round line, so they match.
enum LineIcon: String {
    case mail = """
        M 5.5 4.75 L 18.5 4.75 C 20.4 4.75 21.75 6.1 21.75 8 L 21.75 16 C 21.75 17.9 20.4 19.25 18.5 19.25 \
        L 5.5 19.25 C 3.6 19.25 2.25 17.9 2.25 16 L 2.25 8 C 2.25 6.1 3.6 4.75 5.5 4.75 \
        M 6.25 9 L 10.6 12.2 C 11.45 12.8 12.55 12.8 13.4 12.2 L 17.75 9
        """
    case idea = """
        M 9 17.25 C 9 15.6 8.2 14.9 7.2 13.8 C 6 12.5 5.25 10.9 5.25 9 C 5.25 5.25 8.25 2.25 12 2.25 \
        C 15.75 2.25 18.75 5.25 18.75 9 C 18.75 10.9 18 12.5 16.8 13.8 C 15.8 14.9 15 15.6 15 17.25 L 9 17.25 \
        M 10 21.5 L 14 21.5
        """
    case page = """
        M 8 2.25 L 16 2.25 C 18.1 2.25 19.5 3.65 19.5 5.75 L 19.5 18.25 C 19.5 20.35 18.1 21.75 16 21.75 \
        L 8 21.75 C 5.9 21.75 4.5 20.35 4.5 18.25 L 4.5 5.75 C 4.5 3.65 5.9 2.25 8 2.25 \
        M 8.75 8 L 15.25 8 M 8.75 12 L 15.25 12 M 8.75 16 L 12 16
        """
    case code = "M 7.5 6.75 L 2.25 12 L 7.5 17.25 M 16.5 6.75 L 21.75 12 L 16.5 17.25 M 13.75 4.5 L 10.25 19.5"
}

/// An icon on a soft tile, so that a column of them lines up.
struct IconTile: View {
    var icon: LineIcon
    @ScaledMetric(relativeTo: .body) private var scaled = 38.0

    private struct Outline: Shape {
        let data: String
        func path(in rect: CGRect) -> Path {
            outline(data, in: CGRect(x: 0, y: 0, width: 24, height: 24), fitting: rect)
                .strokedPath(StrokeStyle(lineWidth: 1.9 * min(rect.width, rect.height) / 24, lineCap: .round, lineJoin: .round))
        }
    }

    var body: some View {
        let size = min(max(scaled, 34), 56)
        Outline(data: icon.rawValue)
            .fill(Color.highlight)
            .frame(width: size * 0.56, height: size * 0.56)
            .frame(width: size, height: size)
            .background(Color.highlight.opacity(0.16), in: .rect(cornerRadius: size * 0.32, style: .continuous))
            .accessibilityHidden(true)
    }
}
