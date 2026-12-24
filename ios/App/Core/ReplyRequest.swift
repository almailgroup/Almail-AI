import Foundation

/// The question as the server expects it.
struct ReplyRequest: Encodable, Equatable, Sendable {
    struct File: Encodable, Equatable, Sendable {
        var name: String
        var kind: Attachment.Kind
        var data: String
    }

    struct Turn: Encodable, Equatable, Sendable {
        var role: Role
        var text: String
        var files: [File] = []
    }

    var messages: [Turn]
    var instructions: String
    var think: Bool

    /// The server takes 14 MB in all, and files grow by a third on the way.
    static let room = 11_500_000

    /// Asks the model to pick up a reply that was cut off.
    static let carryOn = "Continue your last reply exactly where it stopped. Don't repeat anything or comment on the interruption."

    /// Keeps the newest files and only names older ones, so long chats don't resend everything.
    /// `load` gives a file's contents as the server wants them, or nil if they're gone.
    init(history: [Message], instructions: String, think: Bool, room: Int = Self.room, load: (Attachment) -> String?) {
        var room = room
        var turns: [Turn] = []
        for message in history.reversed() {
            var turn = Turn(role: message.role, text: message.text)
            var missing: [String] = []
            for file in message.files {
                if let data = load(file), data.utf8.count <= room {
                    room -= data.utf8.count
                    turn.files.append(File(name: file.name, kind: file.kind, data: data))
                } else {
                    missing.append(file.name)
                }
            }
            if !missing.isEmpty {
                turn.text = "[Attached earlier, no longer available: \(missing.joined(separator: ", "))]\n" + turn.text
            }
            turns.append(turn)
        }
        messages = turns.reversed()
        self.instructions = instructions
        self.think = think
    }
}
