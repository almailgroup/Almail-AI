import Foundation

/// Part of a sentence: ordinary Markdown, or math to be shown differently.
enum InlinePiece: Equatable, Sendable {
    case text(String)
    case math(String)
}

/// Finds \( … \), \[ … \], $$ … $$ and $ … $ in a line of text, and leaves code
/// and prices alone.
enum InlineMath {
    static func pieces(_ text: String) -> [InlinePiece] {
        guard text.contains("$") || text.contains("\\") else { return [.text(text)] }
        let all = Array(text)
        var pieces: [InlinePiece] = []
        var plain = ""
        var index = 0

        func at(_ offset: Int) -> Character? { all.indices.contains(offset) ? all[offset] : nil }
        func find(_ mark: String, from start: Int) -> Int? {
            let mark = Array(mark)
            var at = start
            while at + mark.count <= all.count {
                if Array(all[at..<at + mark.count]) == mark { return at }
                at += all[at] == "\\" ? 2 : 1
            }
            return nil
        }
        func addMath(_ tex: String, next: Int) {
            if !plain.isEmpty { pieces.append(.text(plain)) }
            plain = ""
            pieces.append(.math(tex.trimmingCharacters(in: .whitespacesAndNewlines)))
            index = next
        }

        while index < all.count {
            let character = all[index]
            if character == "`" {
                // Code runs to the same number of ticks.
                var ticks = 1
                while at(index + ticks) == "`" { ticks += 1 }
                var end = index + ticks
                while end < all.count {
                    var run = 0
                    while at(end + run) == "`" { run += 1 }
                    if run == ticks { break }
                    end += max(run, 1)
                }
                // Without an end it may still be on its way, so the rest counts as code for now.
                let stop = min(end + ticks, all.count)
                plain += String(all[index..<stop])
                index = stop
            } else if character == "\\", at(index + 1) == "(" || at(index + 1) == "[" {
                let isBlock = at(index + 1) == "["
                if let end = findClosing(isBlock ? "]" : ")", in: all, from: index + 2) {
                    let body = String(all[index + 2..<end])
                    if !body.allSatisfy(\.isWhitespace), !isBlock || !(Markdown.isWords(body) || body.allSatisfy(\.isNumber)) {
                        addMath(body, next: end + 2)
                        continue
                    }
                }
                plain += String(all[index...index + 1])
                index += 2
            } else if character == "\\" {
                plain.append(character)
                if let next = at(index + 1) { plain.append(next) }
                index += 2
            } else if character == "$" {
                let mark = at(index + 1) == "$" ? "$$" : "$"
                if at(index + mark.count) != "$", let end = find(mark, from: index + mark.count),
                   isMath(all, from: index + mark.count, to: end, mark: mark, before: plain.last) {
                    addMath(String(all[index + mark.count..<end]), next: end + mark.count)
                } else {
                    var run = 0
                    while at(index + run) == "$" { run += 1 }
                    plain += String(repeating: "$", count: run)
                    index += run
                }
            } else {
                plain.append(character)
                index += 1
            }
        }
        if !plain.isEmpty { pieces.append(.text(plain)) }
        return pieces
    }

    private static func findClosing(_ mark: Character, in all: [Character], from start: Int) -> Int? {
        var at = start
        while at + 1 < all.count {
            if all[at] == "\\" {
                if all[at + 1] == mark { return at }
                at += 2
            } else {
                at += 1
            }
        }
        return nil
    }

    /// Tells "$x = 5$" from two prices in one sentence, such as "$5 or 10$".
    private static func isMath(_ all: [Character], from start: Int, to end: Int, mark: String, before: Character?) -> Bool {
        let text = String(all[start..<end])
        let next = all.indices.contains(end + mark.count) ? all[end + mark.count] : nil
        guard let first = text.first, let last = text.last else { return false }
        if let next, next.isNumber || next == "$" { return false }
        if first.isWhitespace || last.isWhitespace {
            guard first == " ", last == " ", has(text, "[\\\\^_]") else { return false }
        }
        // "US$5" and "5$".
        if mark == "$", let before, before.isNumber || (before.isASCII && before.isLetter) { return false }
        if has(text, "\\\\[A-Za-z]") { return true }
        // Words in a script that math doesn't use.
        if text.contains("\n") || text.contains("**") || has(text, "[\\p{L}--[\\p{Latin}\\p{Greek}]]") { return false }
        // "$a/$b", or as much of it as has arrived.
        if has(text, ".[-+*/=<&|:;,.(\\[{]$"), next == nil || (next!.isASCII && next!.isLetter) { return false }
        if !has(text, "^[-+.]?\\p{Nd}") { return !has(text, "[a-z]{2,}\\s+[a-z]{2,}") }
        return !has(text, "[a-z]{4,}|[\\w.,;:!?)]\\s+(?!d[a-z]\\b)[A-Za-z][a-z]+")
    }

    private static func has(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
