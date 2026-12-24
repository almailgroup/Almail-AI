import SwiftUI

struct ChatListView: View {
    /// Shows the chat on an iPhone, where the list fills the screen.
    var onOpen: () -> Void

    @Environment(ChatStore.self) private var store
    @State private var query = ""
    @State private var renaming: Chat?
    @State private var newName = ""
    @State private var isShowingSettings = false
    @Namespace private var glass

    var body: some View {
        List(selection: selection) {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                ForEach(ChatGroup.split(store.saved)) { section in
                    Section(section.group.name) {
                        ForEach(section.chats) { row($0) }
                    }
                }
            } else {
                ForEach(results) { row($0.chat, match: $0.match) }
            }
        }
        .listStyle(.sidebar)
        .overlay {
            if store.saved.isEmpty {
                ContentUnavailableView("Your chats will show up here.", systemImage: "bubble.left.and.bubble.right")
            } else if !query.isEmpty, results.isEmpty {
                ContentUnavailableView("No chats match your search.", systemImage: "magnifyingglass")
            }
        }
        .navigationTitle("Chats")
        .searchable(text: $query, prompt: "Search chats")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape") { isShowingSettings = true }
                    .matchedTransitionSource(id: "settings", in: glass)
            }
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
            ToolbarSpacer(.fixed, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                Button("New chat", systemImage: "square.and.pencil") {
                    store.startNewChat()
                    onOpen()
                }
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView().navigationTransition(.zoom(sourceID: "settings", in: glass))
        }
        .renameAlert($renaming, name: $newName)
    }

    /// Opening a result goes to the words that matched.
    private var selection: Binding<String?> {
        Binding { store.currentID } set: { id in
            guard let id else { return }
            store.open(id, at: results.first { $0.id == id }?.match.messageID)
            onOpen()
        }
    }

    private struct Result: Identifiable {
        var chat: Chat
        var match: ChatMatch
        var id: String { chat.id }
    }

    private var results: [Result] {
        guard !query.isEmpty else { return [] }
        return store.saved.sorted { $0.updatedAt > $1.updatedAt }.compactMap { chat in chat.match(query).map { Result(chat: chat, match: $0) } }
    }

    private func row(_ chat: Chat, match: ChatMatch? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(chat.title.isEmpty ? String(localized: "New chat") : chat.title).lineLimit(1)
            if let snippet = match?.snippet {
                Text(snippet).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .tag(chat.id)
        .swipeActions(edge: .trailing) { deleteButton(chat) }
        .swipeActions(edge: .leading) { pinButton(chat).tint(.orange) }
        .contextMenu {
            pinButton(chat)
            Button("Rename", systemImage: "pencil") {
                newName = chat.title
                renaming = chat
            }
            ShareLink(item: chat.markdown(you: String(localized: "You")), preview: SharePreview(chat.title))
            Divider()
            deleteButton(chat)
        }
    }

    private func pinButton(_ chat: Chat) -> some View {
        Button(chat.pinned ? "Unpin" : "Pin", systemImage: chat.pinned ? "pin.slash" : "pin") {
            withAnimation { store.togglePin(chat.id) }
        }
    }

    private func deleteButton(_ chat: Chat) -> some View {
        Button("Delete", systemImage: "trash", role: .destructive) {
            withAnimation { store.delete(chat.id) }
        }
    }
}

extension View {
    /// Asks for a chat's new name.
    func renameAlert(_ chat: Binding<Chat?>, name: Binding<String>) -> some View {
        modifier(RenameAlert(chat: chat, name: name))
    }
}

private struct RenameAlert: ViewModifier {
    @Binding var chat: Chat?
    @Binding var name: String
    @Environment(ChatStore.self) private var store

    func body(content: Content) -> some View {
        content.alert("Rename", isPresented: Binding { chat != nil } set: { if !$0 { chat = nil } }, presenting: chat) { chat in
            TextField("Chat name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") { store.rename(chat.id, to: name) }
        }
    }
}
