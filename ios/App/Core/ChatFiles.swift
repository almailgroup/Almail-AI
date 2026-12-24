import Foundation

/// Saves chats on the device: one small file for each chat, and one for each attachment.
struct ChatFiles: Sendable {
    let chats: URL
    let attachments: URL

    init(folder: URL) {
        chats = folder.appending(path: "Chats", directoryHint: .isDirectory)
        attachments = folder.appending(path: "Attachments", directoryHint: .isDirectory)
        for folder in [chats, attachments] {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    private func url(_ id: String) -> URL { chats.appending(path: "\(id).json") }

    /// Leaves out files that can't be read, so one bad file never hides the rest.
    func load() -> [Chat] {
        let files = (try? FileManager.default.contentsOfDirectory(at: chats, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            guard let data = try? Data(contentsOf: file), var chat = try? JSONDecoder().decode(Chat.self, from: data) else { return nil }
            chat.settleUnfinishedReplies()
            return chat
        }
    }

    func save(_ chat: Chat) throws {
        try JSONEncoder().encode(chat).write(to: url(chat.id), options: .atomic)
    }

    func delete(_ chat: Chat) {
        try? FileManager.default.removeItem(at: url(chat.id))
        for file in chat.messages.flatMap(\.files) {
            try? FileManager.default.removeItem(at: attachments.appending(path: file.id))
        }
    }

    func saveAttachment(_ data: Data, id: String) throws {
        try data.write(to: attachments.appending(path: id), options: .atomic)
    }

    func attachment(_ id: String) -> Data? {
        try? Data(contentsOf: attachments.appending(path: id))
    }
}
