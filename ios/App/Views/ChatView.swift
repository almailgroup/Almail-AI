import SwiftUI

struct ChatView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var colorScheme
    @State private var renaming: Chat?
    @State private var newName = ""

    var body: some View {
        ZStack {
            if let chat = store.current, !chat.messages.isEmpty {
                MessageList(chat: chat).id(chat.id)
            } else {
                EmptyChatView()
            }
        }
        .safeAreaBar(edge: .bottom) { Composer() }
        .background { Aurora(isDimmed: !isEmpty) }
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(isEmpty ? "" : store.current?.title ?? "")
        .toolbar { toolbar }
        .renameAlert($renaming, name: $newName)
    }

    private var isEmpty: Bool { store.current?.messages.isEmpty ?? true }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if isEmpty {
            ToolbarItem(placement: .principal) {
                // Plain black or white. The bar tints "primary" with what is behind it.
                Wordmark().foregroundStyle(colorScheme == .dark ? Color.white : .black).frame(height: 17)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.snappy) { store.isTemporary.toggle() }
                    store.play(.toggle)
                } label: {
                    Label("Temporary chat", systemImage: store.isTemporary ? "eye.slash.fill" : "eye.slash")
                        .contentTransition(.symbolEffect(.replace))
                }
                .accessibilityAddTraits(store.isTemporary ? .isSelected : [])
            }
        } else {
            if let chat = store.current, !chat.temporary {
                ToolbarItem(placement: .principal) { titleMenu(for: chat) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("New chat", systemImage: "square.and.pencil") { withAnimation(.snappy) { store.startNewChat() } }
            }
        }
    }

    private func titleMenu(for chat: Chat) -> some View {
        Menu { menu(for: chat) } label: {
            HStack(spacing: 5) {
                Text(chat.title).font(.headline).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            }
            // Stays clear of the buttons on either side.
            .frame(maxWidth: sizeClass == .regular ? 420 : 220)
            .contentShape(.rect)
        }
        .tint(.primary)
        .accessibilityLabel(chat.title)
        .accessibilityHint("Chat options")
    }

    @ViewBuilder
    private func menu(for chat: Chat) -> some View {
        ShareLink(item: chat.markdown(you: String(localized: "You")), preview: SharePreview(chat.title))
        Button(chat.pinned ? "Unpin" : "Pin", systemImage: chat.pinned ? "pin.slash" : "pin") { store.togglePin(chat.id) }
        Button("Rename", systemImage: "pencil") {
            newName = chat.title
            renaming = chat
        }
        Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { store.delete(chat.id) } }
    }
}

/// A greeting and a few ways to begin.
private struct EmptyChatView: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 10) {
                    Text(store.isTemporary ? "Temporary chat" : "How can I help?")
                        .font(.largeTitle.weight(.semibold))
                    if store.isTemporary {
                        Text("This chat won't be saved. It's gone when you leave it.").foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.center)
                .contentTransition(.opacity)

                if !store.isTemporary {
                    GlassEffectContainer(spacing: 10) {
                        LazyVGrid(columns: typeSize.isAccessibilitySize ? [GridItem()] : [GridItem(spacing: 10), GridItem()], spacing: 10) {
                            ForEach(Starter.all) { starter in
                                Button { begin(with: starter) } label: {
                                    Label(starter.label, systemImage: starter.symbol)
                                        .font(.subheadline)
                                        .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                                }
                                .buttonStyle(.glass)
                            }
                        }
                    }
                    .frame(maxWidth: 460)
                }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical, alignment: .center) { height, _ in height * 0.82 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    /// Goes before anything already typed, so nothing is lost.
    private func begin(with starter: Starter) {
        if !store.draft.text.hasPrefix(starter.start) { store.draft.text = starter.start + store.draft.text }
        store.play(.toggle)
        store.focus()
    }
}
