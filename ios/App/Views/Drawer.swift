import SwiftUI

/// A sidebar with a page that slides aside to show it.
/// Where there's room, such as on an iPad, the two sit side by side.
struct Drawer<Sidebar: View, Page: View>: View {
    @Binding var isOpen: Bool
    /// A finger has moved it by another notch. Says how far open it is, and whether that took it past the middle.
    var onNotch: (_ openness: Double, _ isHalfway: Bool) -> Void
    @ViewBuilder var sidebar: Sidebar
    @ViewBuilder var page: Page

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var colorScheme
    /// How far open it is while a finger moves it.
    @State private var dragged: CGFloat?

    var body: some View {
        GeometryReader { geometry in
            let isBeside = sizeClass == .regular
            let width = isBeside ? 320 : min(geometry.size.width * 0.82, 350)
            let openness = dragged ?? (isOpen ? 1 : 0)
            let card = Card(radius: isBeside ? 0 : min(openness * 8, 1) * 46, insets: geometry.safeAreaInsets)
            ZStack(alignment: .leading) {
                sidebar
                    .frame(width: width)
                    // Follows the page at a slower pace.
                    .padding(.leading, -40 * (1 - openness))
                    .opacity(openness)
                    .allowsHitTesting(openness == 1)
                    .accessibilityHidden(openness == 0)
                ZStack {
                    page.accessibilityHidden(!isBeside && openness > 0)
                    if !isBeside, openness > 0 {
                        card.fill(.black.opacity((colorScheme == .dark ? 0.5 : 0.18) * openness))
                            .overlay { card.stroke(.primary.opacity(0.14 * openness), lineWidth: 1) }
                            .contentShape(card)
                            .onTapGesture { settle(open: false) }
                            .accessibilityElement()
                            .accessibilityLabel("Close sidebar")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { settle(open: false) }
                    }
                }
                .clipShape(card)
                .padding(.leading, width * openness)
                .padding(.trailing, isBeside ? 0 : -width * openness)
            }
            .gesture(
                DrawerPan(isOpen: isOpen, isRightToLeft: direction == .rightToLeft, isEnabled: !isBeside) { moved in
                    let before = openness
                    let now = min(max((isOpen ? 1 : 0) + moved / width, 0), 1)
                    dragged = now
                    if Int(before * 10) != Int(now * 10) { onNotch(now, (before > 0.5) != (now > 0.5)) }
                } onEnd: { moved, speed in
                    settle(open: (isOpen ? 1 : 0) + (moved + speed * 0.2) / width > 0.5)
                })
        }
        .background { Color.page.ignoresSafeArea() }
        .onChange(of: openness == 0) { hideKeyboard() }
    }

    private var openness: CGFloat { dragged ?? (isOpen ? 1 : 0) }

    private func settle(open: Bool) {
        withAnimation(.smooth) {
            dragged = nil
            isOpen = open
        }
    }

    private func hideKeyboard() {
        guard sizeClass != .regular, openness > 0 else { return }
        UIApplication.shared.hideKeyboard()
    }
}

extension UIApplication {
    func hideKeyboard() {
        sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// The page's outline. It reaches past the safe area, to the edges of the screen.
private struct Card: Shape {
    var radius: CGFloat
    var insets: EdgeInsets

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let sides = max(insets.leading, insets.trailing)
        let screen = CGRect(x: rect.minX - sides, y: rect.minY - insets.top, width: rect.width + sides * 2, height: rect.height + insets.top + insets.bottom)
        // A plain rectangle costs nothing to cut out.
        if radius == 0 { return Path(screen) }
        return Path(roundedRect: screen, cornerRadius: radius, style: .continuous)
    }
}

/// A sideways drag. It leaves up and down to the conversation, and wide tables and code to themselves.
private struct DrawerPan: UIGestureRecognizerRepresentable {
    var isOpen: Bool
    var isRightToLeft: Bool
    var isEnabled: Bool
    /// How far the finger has moved towards open, in points.
    var onChange: (CGFloat) -> Void
    var onEnd: (_ moved: CGFloat, _ speed: CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isOpen = false
        var sign: CGFloat = 1

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y) * 1.4 && (isOpen ? speed.x * sign < 0 : speed.x * sign > 0)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            guard let scroll = other.view as? UIScrollView, other === scroll.panGestureRecognizer else { return false }
            return scroll.contentSize.width > scroll.bounds.width + 1
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        update(pan, context.coordinator)
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) {
        update(pan, context.coordinator)
    }

    private func update(_ pan: UIPanGestureRecognizer, _ coordinator: Coordinator) {
        coordinator.isOpen = isOpen
        coordinator.sign = isRightToLeft ? -1 : 1
        if pan.isEnabled != isEnabled { pan.isEnabled = isEnabled }
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        // Measured against the window, because the page itself is moving.
        let sign = context.coordinator.sign
        let moved = pan.translation(in: pan.view?.window).x * sign
        switch pan.state {
        case .began, .changed: onChange(moved)
        case .ended: onEnd(moved, pan.velocity(in: pan.view?.window).x * sign)
        case .cancelled, .failed: onEnd(0, 0)
        default: break
        }
    }
}
