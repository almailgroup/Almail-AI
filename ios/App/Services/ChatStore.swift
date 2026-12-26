import SwiftUI

/// What has been typed but not sent.
struct Draft: Equatable {
    var text = ""
    var files: [Attachment] = []
    /// The message being edited, if any.
    var editing: String?

    var isEmpty: Bool { files.isEmpty && text.allSatisfy(\.isWhitespace) }
}

/// A short note at the bottom of the screen.
struct Notice: Equatable, Identifiable {
    let id = UUID()
    var text: String
    var canUndo = false
}

/// A reply on its way.
struct LiveReply: Equatable {
    var messageID: String
    /// Whether it adds to a reply that was cut off.
    var carriesOn = false
    var since = Date()
    var state: ReplyState?
    /// Whether all of it is here. It may still be being typed.
    var hasArrived = false
}

/// Asks iOS for a little more time once the app is no longer on screen.
/// It has to be given back when it runs out, or iOS closes the app.
@MainActor
private final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init() {
        id = UIApplication.shared.beginBackgroundTask { [weak self] in self?.end() }
    }

    func end() {
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

/// Every chat, and everything that can be done with one.
@MainActor @Observable
final class ChatStore {
    nonisolated static let newChat = "new"

    let settings: AppSettings
    private(set) var chats: [Chat]
    /// The chat on screen. Nil is a new, empty one.
    var currentID: String? {
        didSet { if oldValue != currentID { leave(oldValue) } }
    }
    /// Whether the next chat should be temporary.
    var isTemporary = false
    var thinkLonger = false
    private(set) var live: [String: LiveReply] = [:]
    /// How many letters of each reply on its way have been typed on screen.
    private(set) var typed: [String: Int] = [:]
    /// Messages left today, once the server has said.
    private(set) var messagesLeft: Int?
    private(set) var notice: Notice?
    /// Set while the person is being asked to agree.
    var isAskingToAgree = false
    /// A message to bring into view, such as a search result.
    var target: String?
    /// Goes up when the message box should get the keyboard.
    private(set) var focusRequests = 0

    @ObservationIgnored private let files: ChatFiles
    @ObservationIgnored private let assistant: any Assistant
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var deleted: Chat?
    /// Attachments not on disk: those not sent yet, and those in temporary chats.
    @ObservationIgnored private var loose: [String: Data] = [:]
    private var drafts: [String: Draft]

    init(settings: AppSettings, folder: URL, assistant: any Assistant) {
        self.settings = settings
        self.assistant = assistant
        files = ChatFiles(folder: folder)
        chats = files.load()
        let saved = UserDefaults.standard.dictionary(forKey: "drafts") as? [String: String] ?? [:]
        drafts = saved.mapValues { Draft(text: $0) }
    }

    #if DEBUG
    /// Only for tests.
    func load(samples: [Chat]) {
        chats = samples
        currentID = samples.first?.id
    }
    #endif

    var current: Chat? { chats.first { $0.id == currentID } }
    /// The chats in the list. Temporary ones aren't.
    var saved: [Chat] { chats.filter { !$0.temporary } }
    var liveReply: LiveReply? { currentID.flatMap { live[$0] } }

    var draft: Draft {
        get { drafts[currentID ?? Self.newChat] ?? Draft() }
        set { drafts[currentID ?? Self.newChat] = newValue }
    }

    func play(_ haptic: Haptic, strength: Float = 1) {
        let strength = strength * settings.haptics.strength
        guard strength > 0 else { return }
        Task { await HapticPlayer.shared.play(haptic, strength: strength) }
    }

    // MARK: Moving around

    /// Puts the keyboard up.
    func focus() {
        focusRequests += 1
    }

    func startNewChat() {
        currentID = nil
        isTemporary = false
        focusRequests += 1
    }

    func open(_ id: String, at message: String? = nil) {
        currentID = id
        if let message {
            change(id) { $0.show(message) }
            target = message
        }
    }

    private func leave(_ id: String?) {
        target = nil
        messagesLeft = nil
        guard let id, let chat = chats.first(where: { $0.id == id }), chat.temporary else { return }
        stop(id)
        for file in chat.messages.flatMap(\.files) { loose[file.id] = nil }
        drafts[id] = nil
        chats.removeAll { $0.id == id }
        isTemporary = false
    }

    // MARK: Sending

    /// Asks a question in a new chat, for Siri and Shortcuts.
    func ask(_ question: String) {
        startNewChat()
        draft = Draft(text: question)
        send()
    }

    func agree() {
        settings.hasAgreed = true
        isAskingToAgree = false
        send()
    }

    func send() {
        let draft = draft
        guard !draft.isEmpty, liveReply == nil else { return }
        guard settings.hasAgreed else {
            isAskingToAgree = true
            return
        }
        let text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let id: String
        if let currentID {
            id = currentID
        } else {
            var chat = Chat(temporary: isTemporary)
            chat.title = chatTitle(from: text, starters: Starter.all.map(\.start), fileName: draft.files.first?.name)
            chats.append(chat)
            id = chat.id
        }
        guard let chat = chats.first(where: { $0.id == id }) else { return }
        let parent = draft.editing.flatMap { chat.message($0) }.map(\.parentID) ?? chat.path.last?.id
        let question = Message(parentID: parent, role: .user, text: text, files: draft.files, thinkLonger: thinkLonger)
        if !chat.temporary {
            for file in draft.files {
                guard let data = loose[file.id] else { continue }
                do {
                    try files.saveAttachment(data, id: file.id)
                    loose[file.id] = nil
                } catch {
                    // Still usable until the app closes.
                    show(String(localized: "This chat couldn't be saved. Your iPhone may be full."))
                }
            }
        }
        change(id) { $0.add(question) }
        drafts[currentID ?? Self.newChat] = nil
        saveDrafts()
        if currentID == nil { currentID = id }
        play(.send)
        reply(to: question, in: id)
    }

    /// Adds another version of a reply.
    func tryAgain(_ message: Message) {
        guard let id = currentID, live[id] == nil, let chat = current,
              let question = message.role == .user ? message : message.parentID.flatMap({ chat.message($0) }) else { return }
        play(.send)
        reply(to: question, in: id)
    }

    /// Picks up a reply that was cut off.
    func carryOn(_ message: Message) {
        guard let id = currentID, live[id] == nil, let chat = current else { return }
        play(.send)
        let history = chat.history(through: message.id) + [Message(role: .user, text: ReplyRequest.carryOn)]
        change(id) { $0.update(message.id) { $0.status = .streaming } }
        run(message.id, in: id, history: history, think: false)
    }

    private func reply(to question: Message, in id: String) {
        guard let chat = chats.first(where: { $0.id == id }) else { return }
        let answer = Message(parentID: question.id, role: .assistant, text: "", thinkLonger: question.thinkLonger, status: .streaming)
        change(id) { $0.add(answer) }
        run(answer.id, in: id, history: chat.history(through: question.id), think: question.thinkLonger)
    }

    private func run(_ answer: String, in id: String, history: [Message], think: Bool) {
        let request = ReplyRequest(history: history, instructions: settings.instructions, think: think) { payload(of: $0) }
        let done = text(of: answer, in: id).count
        live[id] = LiveReply(messageID: answer, carriesOn: done > 0)
        typed[answer] = done
        // A little time to finish if the person switches to another app.
        let background = BackgroundTime()
        tasks[id] = Task {
            defer { background.end() }
            var failure: ReplyFailure?
            var lastSave = Date.distantPast
            var hasStarted = false
            let typing = Task { await typeOut(answer, in: id) }
            let heartbeat = Task { await beat(while: answer, in: id) }
            defer { heartbeat.cancel() }
            do {
                for try await event in assistant.reply(to: request) {
                    guard !Task.isCancelled else { return }
                    switch event {
                    case .start(let left): messagesLeft = left
                    case .status(let state):
                        if state == .searching, live[id]?.state != .searching, isWatched(id) { play(.searching) }
                        live[id]?.state = state
                    case .text(let text):
                        if !hasStarted {
                            heartbeat.cancel()
                            if isWatched(id) { play(.replyStarted) }
                        }
                        hasStarted = true
                        if live[id]?.state != nil { live[id]?.state = nil }
                        change(id, save: false) { $0.update(answer) { $0.text += text } }
                        // Kept as it arrives, so closing the app loses next to nothing.
                        if Date.now.timeIntervalSince(lastSave) > 0.4 {
                            lastSave = .now
                            save(id)
                        }
                    case .done: break
                    case .failed(let problem): failure = ReplyFailure(problem)
                    }
                }
            } catch let error as ReplyFailure {
                failure = error
            } catch {
                failure = ReplyFailure(.failed)
            }
            guard !Task.isCancelled else { return }
            live[id]?.hasArrived = true
            await typing.value
            guard !Task.isCancelled else { return }
            finish(answer, in: id, failure: failure)
        }
    }

    private func text(of message: String, in id: String) -> String {
        chats.first { $0.id == id }?.message(message)?.text ?? ""
    }

    /// Nobody is watching a reply in another chat, or while the app is closed.
    private func isWatched(_ id: String) -> Bool {
        currentID == id && UIApplication.shared.applicationState != .background
    }

    /// A heartbeat that fades away, while there's nothing to read yet.
    private func beat(while answer: String, in id: String) async {
        for step in 0..<6 {
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            guard live[id]?.messageID == answer else { return }
            if isWatched(id), live[id]?.state != .searching { play(.thinking, strength: 1 - 0.14 * Float(step)) }
        }
    }

    /// Types out a reply at an even pace, until it's complete or stopped.
    private func typeOut(_ answer: String, in id: String) async {
        var lastTick = Date.distantPast
        while let reply = live[id], reply.messageID == answer {
            let done = typed[answer] ?? 0
            let text = text(of: answer, in: id)
            let waiting = text.count - done
            if waiting > 0 {
                let step = isWatched(id) ? min(Typing.step(waiting: waiting), waiting) : waiting
                typed[answer] = done + step
                // Felt word by word, like keys far away, and a little deeper on a new line.
                if isWatched(id), Date.now.timeIntervalSince(lastTick) > 0.085 {
                    let letters = text.dropFirst(done).prefix(step)
                    if letters.contains(where: \.isNewline) {
                        play(.newLine)
                        lastTick = .now
                    } else if letters.contains(where: \.isWhitespace) {
                        play(.typing, strength: .random(in: 0.6...1))
                        lastTick = .now
                    }
                }
            } else if reply.hasArrived {
                break
            }
            try? await Task.sleep(for: Typing.pause)
        }
    }

    private func finish(_ answer: String, in id: String, failure: ReplyFailure?) {
        live[id] = nil
        typed[answer] = nil
        tasks[id] = nil
        change(id) { chat in
            chat.updatedAt = .now
            chat.update(answer) { message in
                var failure = failure
                if failure == nil, message.text.isEmpty { failure = ReplyFailure(.failed) }
                message.problem = failure?.problem
                message.retryAt = failure?.retryAt
                let wasCut = failure.map { [.cut, .offline].contains($0.problem) } ?? false
                message.status = failure == nil ? .done : wasCut && !message.text.isEmpty ? .interrupted : .failed
            }
        }
        play(failure == nil ? .replyEnded : .error)
        if failure == nil { nameChat(id) }
    }

    func stop(_ id: String? = nil) {
        guard let id = id ?? currentID, let reply = live[id] else { return }
        tasks[id]?.cancel()
        tasks[id] = nil
        live[id] = nil
        let count = typed.removeValue(forKey: reply.messageID) ?? 0
        change(id) {
            $0.update(reply.messageID) {
                $0.status = .stopped
                // It ends where the person stopped it.
                $0.text = String($0.text.prefix(count))
            }
        }
        play(.stop)
    }

    /// Gives a new chat a better name, using Apple's model on the device.
    private func nameChat(_ id: String) {
        guard let chat = chats.first(where: { $0.id == id }), !chat.temporary, !chat.renamed, chat.messages.count == 2 else { return }
        Task {
            guard let title = await ChatNamer.name(for: chat.messages) else { return }
            change(id) { if !$0.renamed { $0.title = title } }
        }
    }

    // MARK: Editing

    func edit(_ message: Message) {
        draft = Draft(text: message.text, files: message.files, editing: message.id)
        thinkLonger = message.thinkLonger
        play(.lift)
        focusRequests += 1
    }

    func cancelEditing() {
        draft = Draft()
        play(.off)
    }

    /// Moves to an earlier or later version of a message.
    func showVersion(of message: Message, by step: Int) {
        guard let chat = current else { return }
        let versions = chat.versions(of: message)
        guard let index = versions.firstIndex(where: { $0.id == message.id }), versions.indices.contains(index + step) else { return }
        change(chat.id) { $0.show(versions[index + step].id) }
        play(.tap)
    }

    // MARK: Attachments

    nonisolated static let maxFiles = 10
    nonisolated static let maxBytes = 8_000_000

    func attach(_ file: LoadedFile) {
        let size = draft.files.reduce(0) { $0 + $1.size }
        guard draft.files.count < Self.maxFiles, size + file.data.count <= Self.maxBytes else {
            show(String(localized: "You can attach up to 10 files, 8 MB in all."))
            play(.error)
            return
        }
        loose[file.attachment.id] = file.data
        draft.files.append(file.attachment)
        play(.attach)
    }

    func removeFile(_ file: Attachment) {
        draft.files.removeAll { $0.id == file.id }
        loose[file.id] = nil
        play(.off)
    }

    func data(of file: Attachment) -> Data? {
        loose[file.id] ?? files.attachment(file.id)
    }

    private func payload(of file: Attachment) -> String? {
        guard let data = data(of: file) else { return nil }
        return file.kind == .text ? String(decoding: data, as: UTF8.self) : "data:\(file.type);base64,\(data.base64EncodedString())"
    }

    // MARK: The list

    func rename(_ id: String, to title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        change(id) {
            $0.title = title
            $0.renamed = true
        }
        play(.tap)
    }

    func togglePin(_ id: String) {
        change(id) { $0.pinned.toggle() }
        play(chats.first { $0.id == id }?.pinned == true ? .pin : .off)
    }

    func delete(_ id: String) {
        finishDeleting()
        guard let chat = chats.first(where: { $0.id == id }) else { return }
        stop(id)
        // Read again, because stopping may have changed it.
        deleted = chats.first { $0.id == id } ?? chat
        chats.removeAll { $0.id == id }
        if currentID == id { currentID = nil }
        play(.delete)
        show(String(localized: "Chat deleted"), canUndo: true)
    }

    func undoDelete() {
        guard let deleted else { return }
        self.deleted = nil
        chats.append(deleted)
        notice = nil
        play(.undo)
    }

    /// Takes the files away once there's no going back.
    func finishDeleting() {
        guard let deleted else { return }
        self.deleted = nil
        files.delete(deleted)
        drafts[deleted.id] = nil
        saveDrafts()
    }

    func deleteAll() {
        finishDeleting()
        for id in Array(live.keys) { stop(id) }
        currentID = nil
        for chat in chats {
            files.delete(chat)
            drafts[chat.id] = nil
        }
        chats = []
        saveDrafts()
        play(.delete)
        show(String(localized: "All chats deleted"))
    }

    // MARK: Notices

    func show(_ text: String, canUndo: Bool = false) {
        let notice = Notice(text: text, canUndo: canUndo)
        self.notice = notice
        AccessibilityNotification.Announcement(text).post()
        noticeTask?.cancel()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(canUndo ? 6 : 4))
            guard !Task.isCancelled, self.notice == notice else { return }
            self.notice = nil
            if canUndo { finishDeleting() }
        }
    }

    func copy(_ text: String) {
        UIPasteboard.general.string = text
        play(.copy)
    }

    // MARK: Saving

    private func change(_ id: String, save: Bool = true, _ change: (inout Chat) -> Void) {
        guard let index = chats.firstIndex(where: { $0.id == id }) else { return }
        change(&chats[index])
        if save { self.save(id) }
    }

    private func save(_ id: String) {
        guard let chat = chats.first(where: { $0.id == id }), !chat.temporary else { return }
        do {
            try files.save(chat)
        } catch {
            show(String(localized: "This chat couldn't be saved. Your iPhone may be full."))
        }
    }

    func saveDrafts() {
        let texts = drafts.filter { id, draft in
            draft.editing == nil && !draft.text.isEmpty && !(chats.first { $0.id == id }?.temporary ?? false)
        }
        UserDefaults.standard.set(texts.mapValues(\.text), forKey: "drafts")
    }

    /// Called when the app leaves the screen.
    func saveEverything() {
        saveDrafts()
        finishDeleting()
        for id in live.keys { save(id) }
    }
}
