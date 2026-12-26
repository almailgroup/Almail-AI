import SwiftUI

struct ChatView: View {
    var isSidebarOpen: Bool
    var toggleSidebar: () -> Void

    @Environment(ChatStore.self) private var store
    @State private var renaming: Chat?
    @State private var newName = ""

    var body: some View {
        ZStack {
            if let chat = store.current, !chat.messages.isEmpty {
                MessageList(chat: chat).id(chat.id).transition(.opacity)
            } else {
                EmptyChatView().transition(.opacity)
            }
        }
        .unless("composer") { $0.safeAreaBar(edge: .bottom) { Composer() } }
        .background { BackdropView(mood: isEmpty ? .home : store.liveReply == nil ? .reading : .replying) }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .renameAlert($renaming, name: $newName)
    }

    private var isEmpty: Bool { store.current?.messages.isEmpty ?? true }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: toggleSidebar) { MenuIcon().foregroundStyle(Color.ink).frame(minWidth: 30, minHeight: 30) }
                .tint(.primary)
                .accessibilityLabel(isSidebarOpen ? "Close sidebar" : "Open sidebar")
        }
        if isEmpty {
            ToolbarItem(placement: .principal) {
                Wordmark().foregroundStyle(Color.ink).frame(height: 17)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.smooth) { store.isTemporary.toggle() }
                    store.play(store.isTemporary ? .on : .off)
                } label: {
                    Label("Temporary chat", systemImage: store.isTemporary ? "eye.slash.fill" : "eye.slash")
                        .contentTransition(.symbolEffect(.replace))
                }
                .tint(store.isTemporary ? Color.highlight : .primary)
                .accessibilityAddTraits(store.isTemporary ? .isSelected : [])
            }
        } else {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("New chat", systemImage: "square.and.pencil") {
                    store.play(.fresh)
                    withAnimation(.smooth) { store.startNewChat() }
                }
                    .tint(.primary)
                if let chat = store.current, !chat.temporary {
                    Menu("Chat options", systemImage: "ellipsis") { menu(for: chat) }.tint(.primary)
                }
            }
        }
    }

    @ViewBuilder
    private func menu(for chat: Chat) -> some View {
        Section(chat.title) {
            ShareLink(item: SharedChat(chat: chat), preview: SharePreview(chat.title))
            Button(chat.pinned ? "Unpin" : "Pin", systemImage: chat.pinned ? "pin.slash" : "pin") { store.togglePin(chat.id) }
            Button("Rename", systemImage: "pencil") {
                newName = chat.title
                renaming = chat
            }
        }
        Button("Delete", systemImage: "trash", role: .destructive) { withAnimation(.smooth) { store.delete(chat.id) } }
    }
}

/// A chat to share. It's only written out once it is shared, not each time its row is drawn.
struct SharedChat: Transferable {
    var chat: Chat

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { $0.chat.markdown(you: String(localized: "You")) }
    }
}

/// A greeting, and a few ways to begin just above the message box.
private struct EmptyChatView: View {
    @Environment(ChatStore.self) private var store

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 0)
                    greeting
                    Spacer(minLength: 0)
                    if !store.isTemporary, store.draft.isEmpty { starters }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: 780)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            // Not when a button is tapped, because the ways to begin bring the keyboard up.
            .contentShape(.rect)
            .onTapGesture { UIApplication.shared.hideKeyboard() }
        }
        .animation(.smooth, value: store.draft.isEmpty)
    }

    private var greeting: some View {
        VStack(spacing: 18) {
            LogoMark.adaptive.frame(width: 128).entrance()
            VStack(spacing: 8) {
                Text(store.isTemporary ? "Temporary chat" : "How can I help?")
                    .font(.title.weight(.bold))
                    .contentTransition(.opacity)
                if store.isTemporary {
                    Text("This chat won't be saved. It's gone when you leave it.").foregroundStyle(.secondary).transition(.opacity)
                }
            }
            .multilineTextAlignment(.center)
            .entrance(delay: 0.08)
        }
    }

    private var starters: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(Starter.all.enumerated()), id: \.element.id) { index, starter in
                Button { begin(with: starter) } label: {
                    // Only as wide as its words, so a tap beside them does nothing.
                    HStack(spacing: 13) {
                        IconTile(icon: starter.icon)
                        Text(starter.label).font(.body.weight(.medium))
                    }
                    .frame(minHeight: 50)
                    .contentShape(.rect)
                }
                .buttonStyle(PressableStyle(scale: 0.97))
                .entrance(delay: 0.14 + Double(index) * 0.06)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity.combined(with: .offset(y: 14)))
    }

    /// Goes before anything already typed, so nothing is lost.
    private func begin(with starter: Starter) {
        if !store.draft.text.hasPrefix(starter.start) { store.draft.text = starter.start + store.draft.text }
        store.play(.tap)
        store.focus()
    }
}
