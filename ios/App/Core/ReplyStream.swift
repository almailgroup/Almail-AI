import Foundation

/// What the server sends while it answers.
enum ReplyEvent: Equatable, Sendable {
    /// Messages left today.
    case start(left: Int?)
    case status(ReplyState)
    case text(String)
    case done
    case failed(Problem)
}

enum ReplyState: String, Sendable {
    case thinking, searching, calculating, waiting
}

/// Turns the bytes of an answer into events. Each line is one JSON object.
struct ReplyParser {
    private var line: [UInt8] = []

    /// Splits on the newline byte alone. Splitting text into lines would also
    /// break on characters that may appear inside the JSON, such as U+2028.
    mutating func add(_ byte: UInt8) -> ReplyEvent? {
        guard byte == UInt8(ascii: "\n") else {
            line.append(byte)
            return nil
        }
        return finish()
    }

    /// The last line may come without a newline.
    mutating func finish() -> ReplyEvent? {
        defer { line.removeAll(keepingCapacity: true) }
        return Self.event(Data(line))
    }

    private struct Line: Decodable {
        var type: String
        var text: String?
        var code: String?
        var left: Int?
        var state: String?
    }

    /// Nil for anything this version of the app doesn't know.
    static func event(_ data: Data) -> ReplyEvent? {
        guard let line = try? JSONDecoder().decode(Line.self, from: data) else { return nil }
        switch line.type {
        case "start": return .start(left: line.left)
        case "status": return line.state.flatMap(ReplyState.init).map(ReplyEvent.status)
        case "text": return line.text.map(ReplyEvent.text)
        case "done": return .done
        case "error": return .failed(line.code.flatMap(Problem.init) ?? .failed)
        default: return nil
        }
    }
}

struct ReplyFailure: Error, Equatable {
    var problem: Problem
    var retryAt: Date?

    init(_ problem: Problem, retryAt: Date? = nil) {
        self.problem = problem
        self.retryAt = retryAt
    }

    /// An answer that was refused before it began.
    init(status: Int, body: Data, now: Date = .now) {
        struct Refusal: Decodable {
            var error: String?
            var retryAfter: Double?
        }
        let refusal = try? JSONDecoder().decode(Refusal.self, from: body)
        problem = refusal?.error.flatMap(Problem.init) ?? .failed
        retryAt = refusal?.retryAfter.map { now.addingTimeInterval($0) }
    }
}
