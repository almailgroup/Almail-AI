import AppIntents

/// "Ask Almail AI", for Siri, Shortcuts and Spotlight.
struct AskIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Almail AI"
    static let description = IntentDescription("Asks a question in a new chat.")
    static let supportedModes: IntentModes = .foreground

    @Parameter(title: "Question", requestValueDialog: "What would you like to ask?")
    var question: String

    static var parameterSummary: some ParameterSummary {
        Summary("Ask Almail AI \(\.$question)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        ChatStore.shared.ask(question)
        return .result()
    }
}

struct AlmailShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskIntent(),
            phrases: ["Ask \(.applicationName)", "Ask \(.applicationName) a question"],
            shortTitle: "Ask Almail AI",
            systemImageName: "sparkle")
        AppShortcut(
            intent: NewChatIntent(),
            phrases: ["New chat in \(.applicationName)", "Start a chat in \(.applicationName)"],
            shortTitle: "New chat",
            systemImageName: "square.and.pencil")
    }
}
