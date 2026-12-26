import SwiftUI

struct RootView: View {
    @Environment(ChatStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var isSidebarOpen = false

    var body: some View {
        @Bindable var store = store
        Drawer(isOpen: $isSidebarOpen, onNotch: { store.play($1 ? .halfway : .notch, strength: Float(0.3 + 0.7 * $0)) }) {
            SidebarView(isOpen: isSidebarOpen, onLeave: leaveSidebar)
        } page: {
            NavigationStack {
                ChatView(isSidebarOpen: isSidebarOpen) {
                    withAnimation(.smooth) { isSidebarOpen.toggle() }
                }
            }
        }
        .preferredColorScheme(settings.theme.colorScheme)
        .sheet(isPresented: $store.isAskingToAgree) { AgreeView() }
        .overlay(alignment: .bottom) { NoticeView() }
        .onChange(of: isSidebarOpen) { store.play(isSidebarOpen ? .sidebarOpened : .sidebarClosed) }
        .onAppear { isSidebarOpen = sizeClass == .regular }
        .onChange(of: store.focusRequests, leaveSidebar)
        .onOpenURL { url in
            if url.scheme == "almailai" { store.startNewChat() }
        }
        // Only ordinary links, whatever a reply contains.
        .environment(\.openURL, OpenURLAction { url in
            guard ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") else { return .discarded }
            store.play(.lift)
            return settings.links == .app && WebPage.show(url, theme: settings.theme) ? .handled : .systemAction
        })
    }

    /// Goes back to the chat. Beside the chat, the sidebar can stay.
    private func leaveSidebar() {
        if sizeClass != .regular { withAnimation(.smooth) { isSidebarOpen = false } }
    }
}

/// "Chat deleted", with a way back.
struct NoticeView: View {
    @Environment(ChatStore.self) private var store

    var body: some View {
        ZStack {
            if let notice = store.notice {
                HStack(spacing: 16) {
                    Text(notice.text)
                    if notice.canUndo {
                        Button("Undo") { withAnimation(.smooth) { store.undoDelete() } }.bold().foregroundStyle(Color.highlight)
                    }
                }
                .font(.subheadline)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .glassEffect(.regular.interactive(notice.canUndo))
                .padding(.horizontal, 24)
                .padding(.bottom, 84)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(notice.id)
            }
        }
        .animation(.quick, value: store.notice)
    }
}
