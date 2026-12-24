import SwiftUI

struct MessageList: View {
    var chat: Chat

    @Environment(ChatStore.self) private var store
    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isAtBottom = true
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
                ForEach(path) { message in
                    MessageView(message: message, versions: chat.versions(of: message).map(\.id), live: live(message), isLast: message.id == path.last?.id)
                        .equatable()
                        .background {
                            if highlighted == message.id {
                                RoundedRectangle(cornerRadius: 16).fill(Color.highlight.opacity(0.18)).padding(-8)
                            }
                        }
                        .id(message.id)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(isAtBottom ? .bottom : .top, for: .sizeChanges)
        .scrollDismissesKeyboard(.interactively)
        .modifier(MinimizingToolbar())
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.visibleRect.maxY >= geometry.contentSize.height + geometry.contentInsets.bottom - 60
        } action: { _, isNear in
            withAnimation(.snappy) { isAtBottom = isNear }
        }
        .overlay(alignment: .bottom) {
            if !isAtBottom {
                Button("Scroll to latest message", systemImage: "arrow.down") {
                    withAnimation(.snappy) { position.scrollTo(edge: .bottom) }
                }
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .padding(.bottom, 10)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        // A message just sent is always worth seeing.
        .onChange(of: path.last?.id) { withAnimation(.snappy) { position.scrollTo(edge: .bottom) } }
        .task(id: store.target) { await showTarget() }
    }

    private func live(_ message: Message) -> LiveReply? {
        store.live[chat.id].flatMap { $0.messageID == message.id ? $0 : nil }
    }

    private func showTarget() async {
        guard let target = store.target, chat.message(target) != nil else { return }
        try? await Task.sleep(for: .milliseconds(150))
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
