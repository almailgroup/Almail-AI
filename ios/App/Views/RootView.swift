import SwiftUI

struct RootView: View {
    @Environment(ChatStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @State private var column = NavigationSplitViewColumn.detail

    var body: some View {
        @Bindable var store = store
        NavigationSplitView(preferredCompactColumn: $column) {
            ChatListView { column = .detail }
                .navigationSplitViewColumnWidth(min: 280, ideal: 320)
        } detail: {
            NavigationStack { ChatView() }
        }
        .preferredColorScheme(settings.theme.colorScheme)
        .sheet(isPresented: $store.isAskingToAgree) { AgreeView() }
        .overlay(alignment: .bottom) { NoticeView() }
        .sensoryFeedback(trigger: store.haptic) { _, event in
            settings.haptics ? event?.haptic.feedback : nil
        }
        .onChange(of: store.focusRequests) { column = .detail }
        .onOpenURL { url in
            if url.scheme == "almailai" { store.startNewChat() }
        }
        // Only ordinary links, whatever a reply contains.
        .environment(\.openURL, OpenURLAction { url in
            ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") ? .systemAction : .discarded
        })
    }
}

/// "Chat deleted", with a way back.
private struct NoticeView: View {
    @Environment(ChatStore.self) private var store

    var body: some View {
        ZStack {
            if let notice = store.notice {
                HStack(spacing: 16) {
                    Text(notice.text)
                    if notice.canUndo {
                        Button("Undo") { store.undoDelete() }.bold()
                    }
                }
                .font(.subheadline)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .glassEffect(.regular.interactive(notice.canUndo))
                .padding(.horizontal, 24)
                .padding(.bottom, 76)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(notice.id)
            }
        }
        .animation(.snappy, value: store.notice)
    }
}
