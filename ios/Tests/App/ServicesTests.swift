#if canImport(UIKit)
import Metal
import SwiftUI
import Testing
@testable import AlmailAI

/// Answers in place of the internet. No test ever reaches the real server.
private final class FakeServer: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var body = ""
    nonisolated(unsafe) static var isDown = false
    nonisolated(unsafe) static var last: URLRequest?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.last = request
        guard !Self.isDown else { return client!.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    static var assistant: WorkerAssistant {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeServer.self]
        return WorkerAssistant(visitor: "visitor-1", session: URLSession(configuration: configuration))
    }
}

@Suite(.serialized)
struct WorkerAssistantTests {
    private func ask(status: Int = 200, body: String = "", isDown: Bool = false) async -> (events: [ReplyEvent], failure: ReplyFailure?) {
        (FakeServer.status, FakeServer.body, FakeServer.isDown) = (status, body, isDown)
        var events: [ReplyEvent] = []
        do {
            let request = ReplyRequest(history: [Message(role: .user, text: "Hi")], instructions: "", think: false) { _ in nil }
            for try await event in FakeServer.assistant.reply(to: request) { events.append(event) }
            return (events, nil)
        } catch {
            return (events, error as? ReplyFailure)
        }
    }

    @Test func streamsAnAnswer() async {
        let result = await ask(body: "{\"type\":\"start\",\"left\":9}\n{\"type\":\"text\",\"text\":\"Hello\"}\n{\"type\":\"done\"}\n")
        #expect(result.events == [.start(left: 9), .text("Hello"), .done])
        #expect(result.failure == nil)
        #expect(FakeServer.last?.value(forHTTPHeaderField: "Origin") == "app://almail-ai")
        #expect(FakeServer.last?.value(forHTTPHeaderField: "X-Visitor") == "visitor-1")
        #expect(FakeServer.last?.httpMethod == "POST")
    }

    @Test func noticesWhenAnAnswerStopsEarly() async {
        let result = await ask(body: "{\"type\":\"text\",\"text\":\"Hel\"}\n")
        #expect(result.events == [.text("Hel")])
        #expect(result.failure == ReplyFailure(.cut))
    }

    @Test func passesOnRefusals() async {
        #expect(await ask(status: 429, body: #"{"error":"daily"}"#).failure == ReplyFailure(.daily))
        #expect(await ask(status: 500, body: "Oops").failure == ReplyFailure(.failed))
        #expect(await ask(isDown: true).failure == ReplyFailure(.offline))
    }
}

struct FileTests {
    private func fixture(_ name: String) throws -> LoadedFile {
        let url = try #require(Bundle(for: FakeServer.self).url(forResource: name, withExtension: nil))
        return try FileLoader.load(Data(contentsOf: url), name: name)
    }

    @Test func readsOfficeFiles() throws {
        #expect(String(decoding: try fixture("letter.docx").data, as: UTF8.self) == "Dear Sara,\n\nItem\tCost\n\nشكرًا")
        #expect(String(decoding: try fixture("sales.xlsx").data, as: UTF8.self) == "Sheet: May\nShop\t\tDay\n0.3\tTRUE\t2025-12-09")
        #expect(String(decoding: try fixture("talk.pptx").data, as: UTF8.self) == "Slide 1\nWelcome\nNotes: Smile")
    }

    @Test func shrinksPhotos() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 1000), format: format).pngData { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4000, height: 1000))
        }
        let file = try FileLoader.load(photo, name: "beach.png")
        #expect(file.attachment.name == "beach.jpg")
        #expect(file.attachment.type == "image/jpeg")
        #expect(UIImage(data: file.data)?.size == CGSize(width: 1600, height: 400))
    }

    @Test func explainsWhatItCannotUse() {
        let cases: [(Data, String, FileProblem)] = [
            (Data("%PDF-1.4 broken".utf8), "a.pdf", .damaged("a.pdf")),
            (Data("not a picture".utf8), "a.png", .badImage("a.png")),
            (Data([1, 0, 2, 0]), "a.zip", .unsupported("a.zip")),
            (Data(" \n".utf8), "a.txt", .empty("a.txt")),
            (Data("PK nonsense, and enough of it".utf8), "a.docx", .damaged("a.docx")),
            (Data([0xD0, 0xCF, 0x11, 0xE0]), "a.xlsx", .locked("a.xlsx")),
            (Data(repeating: 65, count: 400_001), "a.md", .tooLong("a.md")),
            (Data(count: 8_000_001), "a.csv", .tooBig("a.csv")),
        ]
        for (data, name, problem) in cases {
            #expect(throws: problem) { try FileLoader.load(data, name: name) }
        }
    }

    @Test func readsTextFiles() throws {
        let file = try FileLoader.load(Data("let a = 1".utf8), name: "main.swift")
        #expect(file.attachment.kind == .text)
        #expect(file.data == Data("let a = 1".utf8))
    }
}

/// Answers with whatever a test asks for.
private struct Script: Assistant {
    var events: [ReplyEvent] = [.text("Hello"), .done]
    var failure: ReplyFailure?
    var isEndless = false

    func reply(to request: ReplyRequest) -> AsyncThrowingStream<ReplyEvent, any Error> {
        AsyncThrowingStream { continuation in
            for event in events { continuation.yield(event) }
            if !isEndless { continuation.finish(throwing: failure) }
        }
    }
}

struct HapticTests {
    @Test func everyFeelIsDifferentAndPlayable() {
        #expect(Set(Haptic.allCases.map(\.beats)).count == Haptic.allCases.count)
        for haptic in Haptic.allCases {
            var end = 0.0
            for beat in haptic.beats {
                #expect(beat.start >= end, "\(haptic) overlaps itself")
                #expect([beat.from, beat.to, beat.sharpness, beat.endSharpness].allSatisfy { (0...1).contains($0) }, "\(haptic) is out of range")
                end = beat.start + beat.length
            }
            #expect(end < 0.5, "\(haptic) lasts too long")
            #expect(throws: Never.self) { try haptic.pattern(strength: 0.5) }
        }
    }

    @MainActor @Test func theOldSwitchIsRemembered() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        #expect(AppSettings(defaults: defaults).haptics == .strong)
        defaults.set(false, forKey: "haptics")
        let settings = AppSettings(defaults: defaults)
        #expect(settings.haptics == .off)
        settings.haptics = .soft
        settings.backdrop = .christmas
        #expect(AppSettings(defaults: defaults).tint == .pine)
        settings.tint = Tint(rawValue: 0x5B45C9)
        #expect(AppSettings(defaults: defaults).tint.rawValue == 0x5B45C9)
        #expect(AppSettings(defaults: defaults).haptics == .soft)
        #expect(AppSettings(defaults: defaults).backdrop == .christmas)
    }
}

@MainActor
struct BackdropTests {
    /// They're built on the device, so a mistake in one would only show as a missing picture.
    @Test(arguments: Backdrop.allCases) func canBeDrawn(_ backdrop: Backdrop) {
        let painter = ScenePainter.painter(for: backdrop)
        #expect((painter != nil) == (backdrop != .plain))
        guard let painter, backdrop.isPicture else { return }
        for isLight in [false, true] {
            let picture = backdrop.picture(isLight: isLight).flatMap { Picture.read($0, isLight: isLight, side: 640, on: painter.device) }
            #expect(picture?.texture.height == 640, "No picture for \(backdrop)")
        }
    }

    /// The page with all the themes asks for every picture at once.
    @Test(.timeLimit(.minutes(1))) func picturesLoadTogether() async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        await withTaskGroup(of: Bool.self) { group in
            for backdrop in Backdrop.allCases where backdrop.isPicture {
                for isLight in [false, true] {
                    group.addTask { await Picture.load(backdrop, isLight: isLight, isSmall: true, on: device) != nil }
                }
            }
            for await isLoaded in group { #expect(isLoaded) }
        }
    }

    /// Red roses must come out red, not blue.
    @Test func picturesKeepTheirColors() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let url = try #require(Backdrop.rose.picture(isLight: false))
        let rose = try #require(Picture.read(url, isLight: false, side: 640, on: device)).texture
        var dot = [UInt8](repeating: 0, count: 4)
        var (red, blue) = (0, 0)
        for step in 1..<20 {
            rose.getBytes(&dot, bytesPerRow: 4, from: MTLRegionMake2D(rose.width * step / 20, rose.height * 3 / 5, 1, 1), mipmapLevel: 0)
            blue += Int(dot[0])
            red += Int(dot[2])
        }
        #expect(red > 19 * 45 && red > blue * 2, "red \(red), blue \(blue)")
    }

    /// Whatever color is picked, words must stay easy to read.
    @Test(arguments: [0x01796F, 0xFFFFFF, 0x000000, 0xFFFF00, 0x00FF00, 0x0000FF] as [UInt32]) func anyTintWorks(_ hex: UInt32) {
        let tint = Tint(rawValue: hex)
        let glow = tint.glow
        #expect(glow.max() <= 1 && 0.2126 * pow(glow.x, 2.2) + 0.7152 * pow(glow.y, 2.2) + 0.0722 * pow(glow.z, 2.2) < 0.2)
        if tint == .pine { #expect(glow == tint.parts) }
        _ = tint.palette
    }
}

@MainActor
struct ChatStoreTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

    private func store(_ script: Script = Script(), hasAgreed: Bool = true) -> ChatStore {
        let settings = AppSettings(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        settings.hasAgreed = hasAgreed
        return ChatStore(settings: settings, folder: folder, assistant: script)
    }

    private func wait(for store: ChatStore, _ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(condition())
    }

    @Test func asksBeforeSendingAnything() async throws {
        let store = store(hasAgreed: false)
        store.draft.text = "Hi"
        store.send()
        #expect(store.isAskingToAgree)
        #expect(store.chats.isEmpty)
        #expect(store.draft.text == "Hi")

        store.agree()
        #expect(!store.isAskingToAgree)
        try await wait(for: store) { store.current?.path.last?.status == .done }
        #expect(store.current?.path.map(\.text) == ["Hi", "Hello"])
        #expect(store.draft.isEmpty)
    }

    @Test func savesAReplyWhileItArrives() async throws {
        let store = store(Script(events: [.text("So far")], isEndless: true))
        store.draft.text = "Hi"
        store.send()
        try await wait(for: store) { store.current?.path.last?.text == "So far" }
        let saved = try #require(ChatFiles(folder: folder).load().first?.path.last)
        #expect(saved.text == "So far")
        #expect(saved.status == .interrupted)
        store.stop()
        #expect(store.current?.path.last?.status == .stopped)
    }

    @Test func showsWhatHappensAfterTheFirstWords() async throws {
        let store = store(Script(events: [.status(.thinking), .text("First, "), .status(.calculating)], isEndless: true))
        store.draft.text = "Hi"
        store.send()
        try await wait(for: store) { store.liveReply?.state == .calculating }
        #expect(store.current?.path.last?.text == "First, ")

        let other = self.store(Script(events: [.status(.thinking), .text("Done")], isEndless: true))
        other.draft.text = "Hi"
        other.send()
        try await wait(for: other) { other.current?.path.last?.text == "Done" }
        #expect(other.liveReply?.state == nil)
    }

    @Test func typesAtAnEvenPaceAndStopsWhereItIs() async throws {
        let text = String(repeating: "Some words. ", count: 100)
        let store = store(Script(events: [.text(text), .done]))
        store.draft.text = "Hi"
        store.send()
        let answer = try #require(store.liveReply?.messageID)
        try await wait(for: store) { store.typed[answer] ?? 0 > 40 }
        // All of it is already safe on disk.
        #expect(ChatFiles(folder: folder).load().first?.path.last?.text == text)
        let count = try #require(store.typed[answer])
        #expect(count < text.count)
        store.stop()
        #expect(store.current?.path.last?.text == String(text.prefix(count)))
        #expect(store.typed.isEmpty)
    }

    @Test func doesNotTypeInAChatNobodyIsWatching() async throws {
        let text = String(repeating: "Some words. ", count: 2000)
        let store = store(Script(events: [.text(text), .done]))
        store.draft.text = "Hi"
        store.send()
        let id = try #require(store.currentID)
        store.startNewChat()
        try await wait(for: store) { store.live[id] == nil }
        #expect(store.chats.first { $0.id == id }?.path.last?.text == text)
    }

    @Test func continuesACutReplyInTheSameMessage() async throws {
        let store = store(Script(events: [.text("Half. ")], failure: ReplyFailure(.cut)))
        store.draft.text = "Hi"
        store.send()
        try await wait(for: store) { store.current?.path.last?.status == .interrupted }
        store.carryOn(try #require(store.current?.path.last))
        try await wait(for: store) { store.liveReply == nil }
        #expect(store.current?.path.map(\.text) == ["Hi", "Half. Half. "])
    }

    @Test func editingAndTryingAgainKeepVersions() async throws {
        let store = store()
        store.draft.text = "One"
        store.send()
        try await wait(for: store) { store.liveReply == nil }
        store.tryAgain(try #require(store.current?.path.last))
        try await wait(for: store) { store.liveReply == nil }
        #expect(store.current?.versions(of: try #require(store.current?.path.last)).count == 2)

        store.edit(try #require(store.current?.path.first))
        #expect(store.draft.text == "One")
        store.draft.text = "Two"
        store.send()
        try await wait(for: store) { store.liveReply == nil }
        let first = try #require(store.current?.path.first)
        #expect(first.text == "Two")
        store.showVersion(of: first, by: -1)
        #expect(store.current?.path.map(\.text) == ["One", "Hello"])
        #expect(store.chats.count == 1)
    }

    @Test func deletingCanBeUndone() async throws {
        let store = store()
        store.draft.text = "Hi"
        store.send()
        try await wait(for: store) { store.liveReply == nil }
        let id = try #require(store.currentID)
        store.delete(id)
        #expect(store.chats.isEmpty)
        store.undoDelete()
        #expect(store.saved.map(\.id) == [id])
        store.delete(id)
        store.saveEverything()
        #expect(ChatFiles(folder: folder).load().isEmpty)
    }

    @Test func temporaryChatsLeaveNothingBehind() async throws {
        let store = store()
        store.isTemporary = true
        store.draft.text = "Secret"
        store.send()
        try await wait(for: store) { store.liveReply == nil }
        #expect(store.current?.path.count == 2)
        #expect(store.saved.isEmpty)
        store.startNewChat()
        #expect(store.chats.isEmpty)
        #expect(ChatFiles(folder: folder).load().isEmpty)
    }

    @Test func attachmentsHaveALimit() throws {
        let store = store()
        let file = LoadedFile(attachment: Attachment(name: "a.pdf", kind: .pdf, type: "application/pdf", size: 5_000_000), data: Data(count: 5_000_000))
        store.attach(file)
        store.attach(file)
        #expect(store.draft.files.count == 1)
        #expect(store.notice != nil)
    }
}
#endif
