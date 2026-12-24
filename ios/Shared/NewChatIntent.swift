import AppIntents

/// Opens the app on a new chat. Used by the widget, Control Center and Siri.
struct NewChatIntent: AppIntent {
    static let title: LocalizedStringResource = "New chat"
    static let description = IntentDescription("Opens Almail AI, ready for your question.")
    static let supportedModes: IntentModes = .foreground

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET
        ChatStore.shared.startNewChat()
        #endif
        return .result()
    }
}
