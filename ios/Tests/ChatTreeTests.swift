import Foundation
import Testing
@testable import AlmailAI

struct ChatTreeTests {
    /// One question, one answer, and a second question.
    private func chat() -> Chat {
        var chat = Chat()
        chat.add(Message(id: "q1", role: .user, text: "First"))
        chat.add(Message(id: "a1", parentID: "q1", role: .assistant, text: "Answer"))
        chat.add(Message(id: "q2", parentID: "a1", role: .user, text: "Second"))
        return chat
    }

    @Test func showsMessagesInOrder() {
        #expect(chat().path.map(\.id) == ["q1", "a1", "q2"])
        #expect(Chat().path.isEmpty)
    }

    @Test func editingKeepsTheOldVersionAndWhatFollowedIt() {
        var chat = chat()
        chat.add(Message(id: "q1b", role: .user, text: "First, edited"))
        #expect(chat.path.map(\.id) == ["q1b"])
        #expect(chat.versions(of: chat.message("q1b")!).map(\.id) == ["q1", "q1b"])

        chat.show("q1")
        #expect(chat.path.map(\.id) == ["q1", "a1", "q2"])
    }

    @Test func tryingAgainAddsAVersion() {
        var chat = chat()
        chat.add(Message(id: "a1b", parentID: "q1", role: .assistant, text: "Better"))
        #expect(chat.path.map(\.id) == ["q1", "a1b"])
        chat.show("q2")
        #expect(chat.path.map(\.id) == ["q1", "a1", "q2"])
    }

    @Test func emptyFailuresAreNotVersions() {
        var chat = chat()
        chat.add(Message(id: "x", parentID: "q1", role: .assistant, text: "", status: .failed, problem: .busy))
        #expect(chat.versions(of: chat.message("a1")!).map(\.id) == ["a1"])
        #expect(chat.versions(of: chat.message("x")!).map(\.id) == ["a1", "x"])
    }

    @Test func historyStopsAtTheMessage() {
        #expect(chat().history(through: "a1").map(\.id) == ["q1", "a1"])
        #expect(chat().history(through: "missing").isEmpty)
    }

    @Test func aDamagedChatDoesNotLoop() {
        var chat = Chat()
        chat.messages = [Message(id: "a", parentID: "b", role: .user, text: ""), Message(id: "b", parentID: "a", role: .assistant, text: "")]
        #expect(chat.path.isEmpty)
        #expect(chat.history(through: "a").count == 2)
    }
}

struct ChatListTests {
    @Test func groupsByDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kuwait"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 9)))
        func chat(_ title: String, hoursAgo: Double, pinned: Bool = false) -> Chat {
            Chat(title: title, pinned: pinned, updatedAt: now.addingTimeInterval(-hoursAgo * 3600))
        }
        let groups = ChatGroup.split(
            [chat("old", hoursAgo: 900), chat("morning", hoursAgo: 2), chat("last night", hoursAgo: 10), chat("now", hoursAgo: 0),
             chat("this week", hoursAgo: 80), chat("kept", hoursAgo: 900, pinned: true)],
            now: now, calendar: calendar)
        #expect(groups.map(\.group) == [.pinned, .today, .yesterday, .week, .older])
        #expect(groups.map { $0.chats.map(\.title) } == [["kept"], ["now", "morning"], ["last night"], ["this week"], ["old"]])
    }

    @Test func findsWordsInMessagesFirst() {
        var chat = Chat(title: "Coffee")
        chat.add(Message(id: "m", role: .user, text: "Some words that come well before it, then **Café** crème, please"))
        #expect(chat.match("cafe")?.messageID == "m")
        #expect(chat.match("cafe")?.snippet == "…well before it, then Café crème, please")
        #expect(chat.match("coffee") == ChatMatch())
        #expect(chat.match("tea") == nil)
        #expect(chat.match("  ") == nil)
    }

    @Test func namesChats() {
        let starters = ["Explain in simple terms: ", "اشرح بطريقة مبسطة: "]
        #expect(chatTitle(from: "Explain in simple terms: gravity", starters: starters) == "gravity")
        #expect(chatTitle(from: "اشرح بطريقة مبسطة: الجاذبية", starters: starters) == "الجاذبية")
        #expect(chatTitle(from: "Explain in simple terms:", starters: starters) == "Explain in simple terms:")
        #expect(chatTitle(from: "", fileName: "report.pdf") == "report.pdf")
        #expect(chatTitle(from: "One\nTwo") == "One")
        #expect(chatTitle(from: "How many whole numbers from one to five thousand are there") == "How many whole numbers from one to five…")
    }

    @Test func exportsWhatIsOnScreen() {
        var chat = Chat(title: "T")
        chat.add(Message(id: "q", role: .user, text: "Hi", files: [Attachment(name: "a.pdf", kind: .pdf, type: "application/pdf", size: 1)]))
        chat.add(Message(id: "a", parentID: "q", role: .assistant, text: "Hello"))
        #expect(chat.markdown(you: "You") == "# T\n\n**You**\n\nHi\n\n_a.pdf_\n\n---\n\n**Almail AI**\n\nHello\n")
    }
}
