import Foundation
import Testing
@testable import AlmailAI

struct ReplyParserTests {
    private func events(_ text: String) -> [ReplyEvent] {
        var parser = ReplyParser()
        return text.utf8.compactMap { parser.add($0) } + [parser.finish()].compactMap(\.self)
    }

    @Test func readsAWholeAnswer() {
        let answer = """
            {"type":"start","left":41}
            {"type":"status","state":"thinking"}
            {"type":"text","text":"Hello "}
            {"type":"text","text":"مرحبا 👋\\n"}
            {"type":"done"}

            """
        #expect(events(answer) == [.start(left: 41), .status(.thinking), .text("Hello "), .text("مرحبا 👋\n"), .done])
    }

    @Test func leavesOutWhatItDoesNotKnow() {
        // It may pause to calculate halfway, and newer servers say more than this app needs.
        #expect(events("{\"type\":\"text\",\"text\":\"a\"}\n{\"type\":\"status\",\"state\":\"calculating\"}\n{\"type\":\"done\",\"model\":\"x\"}") == [.text("a"), .status(.calculating), .done])
        #expect(events("{\"type\":\"sources\",\"links\":[]}\n{\"type\":\"status\",\"state\":\"dancing\"}\n\nnot json\n{\"type\":\"done\"}") == [.done])
    }

    @Test func keepsUnusualLineBreaksInsideText() {
        #expect(events("{\"type\":\"text\",\"text\":\"a\u{2028}b\u{85}c\"}\n") == [.text("a\u{2028}b\u{85}c")])
    }

    @Test func readsErrors() {
        #expect(events("{\"type\":\"error\",\"code\":\"slow\"}\n{\"type\":\"error\",\"code\":\"new\"}\n") == [.failed(.slow), .failed(.failed)])
        let now = Date(timeIntervalSince1970: 1000)
        #expect(ReplyFailure(status: 429, body: Data(#"{"error":"limit","retryAfter":42}"#.utf8), now: now) == ReplyFailure(.limit, retryAt: now.addingTimeInterval(42)))
        #expect(ReplyFailure(status: 413, body: Data(#"{"error":"too_large"}"#.utf8)) == ReplyFailure(.tooLarge))
        #expect(ReplyFailure(status: 502, body: Data("<html>".utf8)) == ReplyFailure(.failed))
    }
}

struct ReplyRequestTests {
    private let photo = Attachment(name: "photo.jpg", kind: .image, type: "image/jpeg", size: 3)
    private let notes = Attachment(name: "notes.txt", kind: .text, type: "text/plain", size: 3)

    @Test func hasTheShapeTheServerExpects() throws {
        let history = [
            Message(id: "q", role: .user, text: "Look", files: [photo]),
            Message(id: "a", parentID: "q", role: .assistant, text: "Nice"),
        ]
        let request = ReplyRequest(history: history, instructions: "Be brief", think: true) { _ in "data:image/jpeg;base64,AAAA" }
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? NSDictionary
        #expect(json == [
            "messages": [
                ["role": "user", "text": "Look", "files": [["name": "photo.jpg", "kind": "image", "data": "data:image/jpeg;base64,AAAA"]]],
                ["role": "assistant", "text": "Nice", "files": []],
            ],
            "instructions": "Be brief",
            "think": true,
        ] as NSDictionary)
    }

    @Test func leavesOutTheOldestFilesWhenThereIsNoRoom() {
        let history = [Message(id: "1", role: .user, text: "Old", files: [photo]), Message(id: "2", role: .user, text: "New", files: [notes])]
        let request = ReplyRequest(history: history, instructions: "", think: false, room: 12) { _ in "ten bytes!" }
        #expect(request.messages[0] == .init(role: .user, text: "[Attached earlier, no longer available: photo.jpg]\nOld"))
        #expect(request.messages[1].files.map(\.name) == ["notes.txt"])
    }
}

struct ChatFilesTests {
    private let files = ChatFiles(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))

    @Test func savesAndLoads() throws {
        var chat = Chat(title: "Trip", pinned: true)
        chat.add(Message(id: "q", role: .user, text: "سؤال", files: [Attachment(id: "f", name: "a.txt", kind: .text, type: "text/plain", size: 2)]))
        try files.saveAttachment(Data("hi".utf8), id: "f")
        try files.save(chat)
        #expect(files.load() == [chat])
        #expect(files.attachment("f") == Data("hi".utf8))

        files.delete(chat)
        #expect(files.load().isEmpty)
        #expect(files.attachment("f") == nil)
    }

    @Test func keepsTheTextOfAReplyThatWasCutOff() throws {
        var chat = Chat()
        chat.add(Message(id: "a", role: .assistant, text: "So far", status: .streaming))
        try files.save(chat)
        let message = try #require(files.load().first?.messages.first)
        #expect(message.text == "So far")
        #expect(message.status == .interrupted)
    }

    @Test func oneBadFileDoesNotHideTheRest() throws {
        try files.save(Chat(title: "Good"))
        try Data("{".utf8).write(to: files.chats.appending(path: "bad.json"))
        #expect(files.load().map(\.title) == ["Good"])
    }
}
