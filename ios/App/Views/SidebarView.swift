import SwiftUI

/// The logo, search, and every chat.
struct SidebarView: View {
    var isOpen: Bool
    /// Goes back to the chat.
    var onLeave: () -> Void

    private enum Page: Identifiable {
        case settings, customize
        var id: Self { self }
    }

    @Environment(ChatStore.self) private var store
    @State private var query = ""
    @State private var isSearching = false
    @State private var isShowingAll = false
    @State private var page: Page?
    @State private var renaming: Chat?
    @State private var newName = ""
    @FocusState private var isSearchFocused: Bool

    /// How many recent chats to show before "See all".
    private static let recent = 12

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                if isSearching, !trimmedQuery.isEmpty {
                    found
                } else {
                    if !isSearching { places }
                    chats
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .safeAreaBar(edge: .top, spacing: 0) { header }
        .safeAreaBar(edge: .bottom, spacing: 0) { footer }
        .sheet(item: $page) { page in
            switch page {
            case .settings: SettingsView()
            case .customize: NavigationStack { CustomizeView().toolbar { CloseButton() } }.modifier(SheetLook())
            }
        }
        .renameAlert($renaming, name: $newName)
        .onChange(of: isOpen) { if !isOpen { endSearch() } }
    }

    // MARK: Top and bottom

    private var header: some View {
        HStack(spacing: 10) {
            if isSearching {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search chats", text: $query)
                        .focused($isSearchFocused)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("search")
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 46)
                .glassEffect(.regular.interactive(), in: .capsule)
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .trailing)))
            } else {
                HStack(spacing: 11) {
                    LogoMark.adaptive.frame(width: 44)
                    Wordmark().frame(height: 17)
                }
                .foregroundStyle(Color.ink)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .transition(.opacity)
                Spacer()
            }
            RoundButton(isSearching ? "Close search" : "Search", symbol: isSearching ? "xmark" : "magnifyingglass") {
                store.play(.tap)
                if isSearching {
                    withAnimation(.quick) { endSearch() }
                } else {
                    withAnimation(.quick) { isSearching = true }
                    isSearchFocused = true
                }
            }
        }
        .padding(.leading, isSearching ? 14 : 22)
        .padding(.trailing, 14)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    private var footer: some View {
        HStack {
            Button {
                store.startNewChat()
                onLeave()
            } label: {
                Label("New chat", systemImage: "square.and.pencil")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 50)
                    .contentShape(.capsule)
            }
            .buttonStyle(PressableStyle(scale: 0.95))
            .glassEffect(.regular.tint(.accentColor).interactive(), in: .capsule)
            Spacer()
            RoundButton("Settings", symbol: "gearshape") { page = .settings; store.play(.lift) }
        }
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    // MARK: The list

    @ViewBuilder
    private var places: some View {
        place("Temporary chat", symbol: "eye.slash") {
            store.startNewChat()
            store.isTemporary = true
            onLeave()
        }
        place("Customize", symbol: "slider.horizontal.3") { page = .customize; store.play(.lift) }
    }

    private func place(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.body.weight(.medium)).frame(width: 24)
                Text(title).font(.body.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
        }
        .buttonStyle(RowStyle())
    }

    @ViewBuilder
    private var chats: some View {
        let sorted = store.saved.sorted { $0.updatedAt > $1.updatedAt }
        let pinned = sorted.filter(\.pinned), others = sorted.filter { !$0.pinned }
        if sorted.isEmpty {
            Text("Your chats will show up here.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.top, 28)
        }
        if !pinned.isEmpty {
            heading(Text("Pinned"))
            ForEach(pinned) { row($0) }
        }
        if isShowingAll {
            ForEach(ChatGroup.split(others)) { section in
                heading(Text(section.group.name))
                ForEach(section.chats) { row($0) }
            }
        } else if !others.isEmpty {
            heading(Text("Recents"))
            ForEach(others.prefix(Self.recent)) { row($0) }
            if others.count > Self.recent {
                Button { store.play(.tap); withAnimation(.smooth) { isShowingAll = true } } label: {
                    Text("See all").foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                }
                .buttonStyle(RowStyle())
            }
        }
    }

    private func heading(_ text: Text) -> some View {
        text.font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.top, 24)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ chat: Chat, match: ChatMatch? = nil) -> some View {
        let isCurrent = store.currentID == chat.id
        return Button {
            store.open(chat.id, at: match?.messageID)
            onLeave()
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(chat.title.isEmpty ? String(localized: "New chat") : chat.title)
                        .font(.body.weight(isCurrent ? .semibold : .regular))
                        .lineLimit(1)
                        .contentTransition(.opacity)
                    if let snippet = match?.snippet {
                        Text(snippet).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                // Still being answered.
                if store.live[chat.id] != nil { Orb().scaleEffect(0.7).transition(.scale.combined(with: .opacity)) }
            }
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
        }
        .buttonStyle(RowStyle(isSelected: isCurrent))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .contextMenu {
            Button(chat.pinned ? "Unpin" : "Pin", systemImage: chat.pinned ? "pin.slash" : "pin") {
                withAnimation(.smooth) { store.togglePin(chat.id) }
            }
            Button("Rename", systemImage: "pencil") {
                newName = chat.title
                renaming = chat
            }
            ShareLink(item: chat.markdown(you: String(localized: "You")), preview: SharePreview(chat.title))
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) { withAnimation(.smooth) { store.delete(chat.id) } }
        }
        .transition(.opacity.combined(with: .move(edge: .leading)))
        // A row is only drawn anew when this changes. Otherwise its menu keeps saying "Pin" after the chat
        // is pinned, and a search result looks like the row it replaces, without the words that were found.
        .id("\(chat.id) \(chat.pinned) \(chat.title) \(match?.snippet ?? "")")
    }

    // MARK: Search

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }

    @ViewBuilder
    private var found: some View {
        let results = store.saved.sorted { $0.updatedAt > $1.updatedAt }.compactMap { chat in chat.match(trimmedQuery).map { Found(chat: chat, match: $0) } }
        if results.isEmpty {
            ContentUnavailableView("No chats match your search.", systemImage: "magnifyingglass").padding(.top, 40)
        }
        ForEach(results) { row($0.chat, match: $0.match) }
    }

    private struct Found: Identifiable {
        var chat: Chat
        var match: ChatMatch
        var id: String { chat.id }
    }

    private func endSearch() {
        isSearchFocused = false
        isSearching = false
        query = ""
    }
}

private struct RowStyle: ButtonStyle {
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.accentColor.opacity(isSelected ? 0.32 : configuration.isPressed ? 0.18 : 0))
            }
            .contentShape(.rect(cornerRadius: 14))
            .contentShape(.contextMenuPreview, .rect(cornerRadius: 14))
            .animation(.quick, value: configuration.isPressed)
    }
}

extension LogoMark {
    /// The logo in colors that stand out on the app's pages, light or dark.
    static var adaptive: LogoMark { LogoMark(first: .highlight, second: .ink) }
}

/// A round button on glass.
struct RoundButton: View {
    var title: LocalizedStringKey
    var symbol: String
    var action: () -> Void

    init(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 46, height: 46)
                .contentShape(.circle)
        }
        .buttonStyle(PressableStyle())
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(title)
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
