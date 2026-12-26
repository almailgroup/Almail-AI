import SwiftUI

@main
struct AlmailAIApp: App {
    @State private var store = ChatStore.shared
    @State private var speaker = Speaker()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(store.settings)
                .environment(speaker)
                .tint(Color.brand)
                #if DEBUG
                .onAppear { ScrollTrace.start() }
                #endif
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { HapticPlayer.wake() } else { store.saveEverything() }
            if scenePhase == .background { HapticPlayer.rest() }
        }
    }
}

extension ChatStore {
    /// One for the whole app, so Siri and Shortcuts can reach it too.
    static let shared: ChatStore = {
        let settings = AppSettings()
        #if DEBUG
        // Tests use sample answers and a folder of their own.
        if let name = UserDefaults.standard.string(forKey: "standIn") {
            let folder = URL.temporaryDirectory.appending(path: name)
            if UserDefaults.standard.bool(forKey: "reset") {
                try? FileManager.default.removeItem(at: folder)
                UserDefaults.standard.removeObject(forKey: "drafts")
            }
            let store = ChatStore(settings: settings, folder: folder, assistant: StandInAssistant())
            let turns = UserDefaults.standard.integer(forKey: "longChat")
            if turns > 0 { store.addSamples(turns: turns) }
            return store
        }
        #endif
        return ChatStore(settings: settings, folder: .applicationSupportDirectory, assistant: WorkerAssistant(visitor: settings.visitor))
    }()
}
