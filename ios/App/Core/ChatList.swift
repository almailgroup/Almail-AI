import Foundation

/// Part of the list, under one heading.
struct ChatSection: Identifiable, Sendable {
    var group: ChatGroup
    var chats: [Chat]
    var id: ChatGroup { group }
}

/// The headings in the list of chats.
enum ChatGroup: CaseIterable, Sendable {
    case pinned, today, yesterday, week, older

    /// Newest first, split into the headings.
    static func split(_ chats: [Chat], now: Date = .now, calendar: Calendar = .current) -> [ChatSection] {
        let today = calendar.startOfDay(for: now)
        func daysAgo(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: today) ?? today }
        let (yesterday, week) = (daysAgo(1), daysAgo(7))
        let grouped = Dictionary(grouping: chats.sorted { $0.updatedAt > $1.updatedAt }) { chat -> ChatGroup in
            if chat.pinned { return .pinned }
            if chat.updatedAt >= today { return .today }
            if chat.updatedAt >= yesterday { return .yesterday }
            return chat.updatedAt >= week ? .week : .older
        }
        return allCases.compactMap { group in grouped[group].map { ChatSection(group: group, chats: $0) } }
    }
}

struct ChatMatch: Equatable, Sendable {
    var messageID: String?
    /// The words around the match.
    var snippet: String?
}

extension Chat {
    /// Looks in messages first, because that's where a result can jump to.
    func match(_ query: String) -> ChatMatch? {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        for message in messages {
            guard let found = message.text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) else { continue }
            let text = message.text
            let from = text.index(found.lowerBound, offsetBy: -24, limitedBy: text.startIndex) ?? text.startIndex
            let to = text.index(found.upperBound, offsetBy: 60, limitedBy: text.endIndex) ?? text.endIndex
            let words = text[from..<to].filter { !"*`#|".contains($0) }.split(whereSeparator: \.isWhitespace)
                .filter { $0.contains { $0.isLetter || $0.isNumber } }
            return ChatMatch(messageID: message.id, snippet: (from > text.startIndex ? "…" : "") + words.joined(separator: " "))
        }
        let inTitle = title.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        return inTitle ? ChatMatch() : nil
    }

    /// The chat as Markdown, for sharing.
    func markdown(you: String) -> String {
        let turns = path.map { message in
            let files = message.files.isEmpty ? "" : "\n\n_\(message.files.map(\.name).joined(separator: ", "))_"
            return "**\(message.role == .user ? you : "Almail AI")**\n\n\(message.text)\(files)"
        }
        return "# \(title)\n\n\(turns.joined(separator: "\n\n---\n\n"))\n"
    }
}

/// A name for a chat, from its first message.
func chatTitle(from message: String, starters: [String] = [], fileName: String? = nil) -> String {
    let limit = 48
    let message = message.trimmingCharacters(in: .whitespacesAndNewlines)
    var subject = message
    // "Explain in simple terms: gravity" is better called "gravity".
    for starter in starters.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where message.hasPrefix(starter) {
        let rest = message.dropFirst(starter.count).trimmingCharacters(in: .whitespacesAndNewlines)
        if !rest.isEmpty { subject = rest }
    }
    let line = subject.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? fileName ?? ""
    guard line.count > limit else { return line }
    let cut = line.prefix(limit)
    if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) > 20 { return cut[..<space] + "…" }
    return cut + "…"
}
