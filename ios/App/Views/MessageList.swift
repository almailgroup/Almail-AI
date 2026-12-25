import SwiftUI

struct MessageList: View {
    var chat: Chat

    @Environment(ChatStore.self) private var store
    /// Whether to stay with the newest words. Scrolling up stops that, and coming back starts it again.
    @State private var isFollowing = true
    @State private var isTall = false
    @State private var isNearEnd = true
    @State private var barHeight: CGFloat = 0
    @State private var highlighted: String?

    private static let end = "end"

    var body: some View {
        ScrollViewReader { reader in
            conversation(reader)
        }
    }

    private func conversation(_ reader: ScrollViewProxy) -> some View {
        let path = chat.path
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                if chat.temporary {
                    Label("This chat won't be saved. It's gone when you leave it.", systemImage: "eye.slash")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                ForEach(path) { row($0, isLast: $0.id == path.last?.id) }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            Color.clear.frame(height: 1).id(Self.end)
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        // A chat that fits on the screen starts at the top, and has nothing to follow.
        .defaultScrollAnchor(isFollowing && isTall ? .bottom : .top, for: .sizeChanges)
        // Words fade out before they reach the title, so the two never overlap.
        .scrollEdgeEffectHidden(true, for: .top)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { barHeight = $0 }
        .mask {
            VStack(spacing: 0) {
                LinearGradient(stops: [.init(color: .clear, location: 0.86), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(height: barHeight + 6)
                Rectangle()
            }
            .ignoresSafeArea()
        }
        .scrollDismissesKeyboard(.interactively)
        .simultaneousGesture(TapGesture().onEnded { UIApplication.shared.hideKeyboard() })
        .modifier(MinimizingToolbar())
        .onScrollGeometryChange(for: Fit.self) { Fit($0) } action: { old, new in
            if isTall != new.isTall { isTall = new.isTall }
            if isNearEnd != new.isNearEnd { withAnimation(.snappy) { isNearEnd = new.isNearEnd } }
            if new.isNearEnd || !new.isTall {
                follow(true)
            } else if old.height == new.height, old.room == new.room {
                follow(false)
            } else if isFollowing {
                reader.scrollTo(Self.end, anchor: .bottom)
            }
        }
        .overlay(alignment: .bottom) {
            if isTall, !isNearEnd, !isFollowing { latestButton(reader) }
        }
        // A message just sent is always worth seeing.
        .onChange(of: path.last?.id) { goToEnd(reader) }
        .task(id: store.target) { await showTarget(reader) }
    }

    private func row(_ message: Message, isLast: Bool) -> some View {
        MessageView(message: message, versions: chat.versions(of: message).map(\.id), live: live(message), isLast: isLast)
            .equatable()
            .background {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.highlight.opacity(highlighted == message.id ? 0.18 : 0))
                    .padding(-8)
            }
            .id(message.id)
    }

    private func latestButton(_ reader: ScrollViewProxy) -> some View {
        Button("Scroll to latest message", systemImage: "arrow.down") {
            store.play(.tap)
            goToEnd(reader)
        }
        .labelStyle(.iconOnly)
        .font(.body.weight(.semibold))
        .buttonStyle(.glass)
        .tint(.primary)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .padding(.bottom, 10)
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    private func goToEnd(_ reader: ScrollViewProxy) {
        follow(true)
        if isTall { withAnimation(.snappy) { reader.scrollTo(Self.end, anchor: .bottom) } }
    }

    private func follow(_ follows: Bool) {
        if isFollowing != follows { withAnimation(.snappy) { isFollowing = follows } }
    }

    private func live(_ message: Message) -> LiveReply? {
        store.live[chat.id].flatMap { $0.messageID == message.id ? $0 : nil }
    }

    private func showTarget(_ reader: ScrollViewProxy) async {
        guard let target = store.target, chat.message(target) != nil else { return }
        try? await Task.sleep(for: .milliseconds(150))
        follow(false)
        reader.scrollTo(target, anchor: .center)
        withAnimation { highlighted = target }
        store.target = nil
        // Not tied to this task, which ends as soon as the target is cleared.
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation { highlighted = nil }
        }
    }
}

/// How the conversation fits on the screen.
private struct Fit: Equatable {
    var height: CGFloat
    /// What the bars and keyboard leave free.
    var room: CGFloat
    var isNearEnd: Bool
    var isTall: Bool { height > room + 1 }

    init(_ geometry: ScrollGeometry) {
        height = geometry.contentSize.height
        room = geometry.containerSize.height - geometry.contentInsets.top - geometry.contentInsets.bottom
        isNearEnd = geometry.visibleRect.maxY >= geometry.contentSize.height + geometry.contentInsets.bottom - 60
    }
}

/// On iOS 27 the bar at the top makes room while you read.
private struct MinimizingToolbar: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(iOS 27, *) {
            content.toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar)
        } else {
            content
        }
        #else
        // Xcode 26 is only used to test on iOS 26.
        content
        #endif
    }
}
