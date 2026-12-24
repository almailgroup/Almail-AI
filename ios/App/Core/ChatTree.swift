import Foundation

/// A chat is a tree. Editing a message or trying a reply again adds a new
/// version beside the old one, so nothing is thrown away. What's on screen is
/// one path through the tree.
extension Chat {
    static let start = "start"

    /// The messages on screen, oldest first.
    var path: [Message] {
        var children = Dictionary(grouping: messages) { $0.parentID ?? Chat.start }
        var path: [Message] = []
        var key = Chat.start
        // Taking the options out as they're used guards against a damaged chat that loops.
        while let options = children.removeValue(forKey: key) {
            let next = options.first { $0.id == picked[key] } ?? options[options.count - 1]
            path.append(next)
            key = next.id
        }
        return path
    }

    /// The versions of a message, itself included, oldest first.
    func versions(of message: Message) -> [Message] {
        messages.filter { other in
            guard other.parentID == message.parentID, other.role == message.role else { return false }
            // A failed try with nothing in it isn't worth going back to.
            return other.id == message.id || !other.text.isEmpty || !other.files.isEmpty || other.status != .failed
        }
    }

    func message(_ id: String) -> Message? {
        messages.first { $0.id == id }
    }

    /// The conversation up to and including a message.
    func history(through id: String) -> [Message] {
        let byID = Dictionary(messages.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var history: [Message] = []
        var seen = Set<String>()
        var next = byID[id]
        while let message = next, seen.insert(message.id).inserted {
            history.append(message)
            next = message.parentID.flatMap { byID[$0] }
        }
        return history.reversed()
    }

    /// Adds a message and shows it.
    mutating func add(_ message: Message) {
        messages.append(message)
        picked[message.parentID ?? Chat.start] = message.id
        updatedAt = message.at
    }

    mutating func update(_ id: String, _ change: (inout Message) -> Void) {
        guard let index = messages.lastIndex(where: { $0.id == id }) else { return }
        change(&messages[index])
    }

    /// Shows the path that leads to a message.
    mutating func show(_ id: String) {
        for message in history(through: id) {
            picked[message.parentID ?? Chat.start] = message.id
        }
    }

    /// Replies that were being written when the app closed can't still be on their way.
    mutating func settleUnfinishedReplies() {
        for index in messages.indices where messages[index].status == .streaming {
            messages[index].status = .interrupted
        }
    }
}
