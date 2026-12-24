import Foundation

/// Ways to begin, shown on the empty screen.
struct Starter: Identifiable {
    let label: String
    /// Placed in the message box, for the person to finish.
    let start: String
    let symbol: String
    var id: String { label }

    static var all: [Starter] {
        [
            Starter(label: String(localized: "Write an email"), start: String(localized: "Write a short email to "), symbol: "envelope"),
            Starter(label: String(localized: "Explain a topic"), start: String(localized: "Explain in simple terms: "), symbol: "lightbulb"),
            Starter(label: String(localized: "Summarize a text"), start: String(localized: "Summarize the key points of this:\n\n"), symbol: "text.alignleft"),
            Starter(label: String(localized: "Review code"), start: String(localized: "Review this code and point out any problems:\n\n"), symbol: "chevron.left.forwardslash.chevron.right"),
        ]
    }
}

extension Problem {
    var text: String {
        switch self {
        case .offline: String(localized: "Couldn't reach Almail AI. Check your connection and try again.")
        case .limit: String(localized: "You've sent a lot of messages. Wait a minute and try again.")
        case .daily: String(localized: "You've used all your messages for today. They start again tomorrow.")
        case .quota: String(localized: "Almail AI has reached its limit for now. Try again later.")
        case .busy: String(localized: "Almail AI is very busy right now. Try again in a moment.")
        case .slow: String(localized: "This is taking too long. Try again, or ask for something simpler.")
        case .blocked: String(localized: "Almail AI can't answer this one. Try asking it another way.")
        case .tooLarge: String(localized: "This chat has too much attached. Start a new chat or attach less.")
        case .setup: String(localized: "Almail AI isn't set up yet.")
        case .cut: String(localized: "The reply was cut off before the end.")
        case .failed: String(localized: "Something went wrong. Try again.")
        }
    }
}

extension ChatGroup {
    var name: String {
        switch self {
        case .pinned: String(localized: "Pinned")
        case .today: String(localized: "Today")
        case .yesterday: String(localized: "Yesterday")
        case .week: String(localized: "Last 7 days")
        case .older: String(localized: "Older")
        }
    }
}
