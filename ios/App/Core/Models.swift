import Foundation

enum Role: String, Codable, Sendable {
    case user, assistant
}

/// What went wrong with a reply. The words for each are in Problem+Text.swift.
enum Problem: String, Codable, Sendable, CaseIterable {
    case offline, limit, daily, quota, busy, slow, blocked, setup, cut, failed
    case tooLarge = "too_large"
}

struct Attachment: Codable, Identifiable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case image, pdf, text
    }

    var id = UUID().uuidString
    var name: String
    var kind: Kind
    /// Such as "image/jpeg". Office files are kept as the text read from them.
    var type: String
    var size: Int
}

struct Message: Codable, Identifiable, Equatable, Sendable {
    enum Status: String, Codable, Sendable {
        /// Being written right now.
        case streaming
        /// The person pressed stop.
        case stopped
        /// The app closed, or the connection dropped, part of the way through.
        case interrupted
        case failed
        case done
    }

    var id = UUID().uuidString
    /// The message this one follows, or nil at the start of a chat.
    var parentID: String?
    var role: Role
    var text: String
    var at = Date()
    var files: [Attachment] = []
    var thinkLonger = false
    var status = Status.done
    var problem: Problem?
    /// When it makes sense to try again, if the server said so.
    var retryAt: Date?
}

struct Chat: Codable, Identifiable, Equatable, Sendable {
    var id = UUID().uuidString
    var title = ""
    /// Set once the person has chosen the name, so the app won't change it.
    var renamed = false
    var pinned = false
    var updatedAt = Date()
    /// Every version of every message. See ChatTree.swift.
    var messages: [Message] = []
    /// Which version is showing: the parent's id (or "start") to the chosen message's id.
    var picked: [String: String] = [:]
    /// Never saved, and gone once you leave it.
    var temporary = false
}
