import SwiftUI

struct MessageList: View {
    var chat: Chat

    @Environment(ChatStore.self) private var store
    @State private var position = ScrollPosition(idType: String.self)
    /// Whether to stay with the newest words. Scrolling up stops that, and coming back starts it again.
    @State private var isFollowing = true
    @State private var isTall = false
    @State private var highlighted: String?

    var body: some View {
        let path = chat.path
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                if chat.temporary {
                    Label("This chat won't be saved. It's gone when you leave it.", systemImage: "eye.slash")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                ForEach(path) { row($0, isLast: $0.id == path.last?.id) }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        // A chat that fits on the screen starts at the top, and has nothing to follow.
        .defaultScrollAnchor(isFollowing && isTall ? .bottom : .top, for: .sizeChanges)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .scrollDismissesKeyboard(.interactively)
        .modifier(MinimizingToolbar())
        .onScrollGeometryChange(for: Fit.self) { Fit($0) } action: { old, new in
            if isTall != new.isTall { isTall = new.isTall }
            if new.isNearEnd || !new.isTall {
                follow(true)
            } else if old.height == new.height, old.room == new.room {
                follow(false)
            } else if isFollowing {
                position.scrollTo(edge: .bottom)
            }
        }
        .overlay(alignment: .bottom) {
            if isTall, !isFollowing { latestButton }
        }
        // A message just sent is always worth seeing.
        .onChange(of: path.last?.id) { goToEnd() }
        .task(id: store.target) { await showTarget() }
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

    private var latestButton: some View {
        Button("Scroll to latest message", systemImage: "arrow.down") {
            goToEnd()
        }
        .labelStyle(.iconOnly)
        .font(.body.weight(.semibold))
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .padding(.bottom, 10)
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    private func goToEnd() {
        follow(true)
        if isTall { withAnimation(.snappy) { position.scrollTo(edge: .bottom) } }
    }

    private func follow(_ follows: Bool) {
        if isFollowing != follows { withAnimation(.snappy) { isFollowing = follows } }
    }

    private func live(_ message: Message) -> LiveReply? {
        store.live[chat.id].flatMap { $0.messageID == message.id ? $0 : nil }
    }

    private func showTarget() async {
        guard let target = store.target, chat.message(target) != nil else { return }
        try? await Task.sleep(for: .milliseconds(150))
        follow(false)
        position.scrollTo(id: target, anchor: .center)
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
