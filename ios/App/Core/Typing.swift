import Foundation

/// Shows a reply letter by letter, however unevenly it arrives.
enum Typing {
    /// Between one step and the next.
    static let pause = Duration.milliseconds(33)

    /// How many letters to type next: about 90 a second, and up to 400 to keep up with a long reply.
    static func step(waiting: Int) -> Int { min(max(3, waiting / 60), 14) }

    /// The first letters of a reply, tidied so that Markdown only half typed never shows its symbols.
    static func visible(_ text: String, count: Int) -> String {
        let typed = text.prefix(count)
        let coming = text[typed.endIndex...]
        var lines = typed.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        var last = lines.removeLast()
        var fence: String?
        var math: (line: Int, close: String)?

        for (index, line) in (lines + [last]).enumerated() {
            let bare = line.trimmingCharacters(in: .whitespaces)
            if let open = fence {
                if index == lines.count { return finish(lines, open.hasPrefix(bare) ? "" : line) }
                if bare.hasPrefix(open) { fence = nil }
            } else if let open = math {
                if line.contains(open.close) { math = nil }
            } else if bare.hasPrefix("```") || bare.hasPrefix("~~~") {
                // The language shows once it's complete.
                if index == lines.count { return finish(lines, "") }
                fence = String(bare.prefix(3))
            } else if let close = bare.hasPrefix("$$") ? "$$" : bare.hasPrefix("\\[") ? "\\]" : nil, !bare.dropFirst(2).contains(close) {
                math = (index, close)
            }
        }
        let isLineComplete = coming.contains(where: \.isNewline)
        // Math appears all at once.
        if let math, coming.contains(math.close) || !isLineComplete && math.line == lines.count || (lines + [last])[math.line].trimmingCharacters(in: .whitespaces).count == 2 {
            return finish(Array(lines[..<math.line]), "")
        }

        if last.range(of: #"^\s*(#{1,6}|[-*_+>|=~`]+|\d{1,9}[.)]?|[-*+] \[[ xX]?\]?)\s*$"#, options: .regularExpression) != nil { last = "" }

        // Rows are only a table once the line below the names is there.
        let isRow = { (line: String) in line.trimmingCharacters(in: .whitespaces).hasPrefix("|") }
        let rows = lines.reversed().prefix(while: isRow).count
        if rows < 2, isRow(last) || (rows == 1 && last.isEmpty) { return finish(lines.dropLast(rows), "") }

        return finish(lines, tidied(Array(last), coming: Array(coming.prefix { !$0.isNewline }), isComplete: isLineComplete))
    }

    private static func finish(_ lines: [String], _ last: String) -> String {
        (lines + [last]).joined(separator: "\n")
    }

    /// Closes what is still open in a line. `coming` is the rest of it, as far as it has arrived.
    /// Until all of it has, a mark without its end is taken to be the start of something.
    private static func tidied(_ typed: [Character], coming: [Character], isComplete: Bool) -> String {
        let all = typed + coming
        var result = ""
        var open: [(mark: String, start: Int)] = []
        var index = 0

        func at(_ index: Int) -> Character? { all.indices.contains(index) ? all[index] : nil }
        func run(at start: Int) -> Int { all[start...].prefix { $0 == all[start] }.count }
        /// Adds a part that only makes sense as a whole, or waits for its end.
        func add(until end: Int) {
            if end <= typed.count { result += String(all[index..<end]) }
            index = end
        }

        while index < typed.count {
            let character = all[index]
            switch character {
            case "\\":
                if let next = at(index + 1), next == "(" || next == "[" {
                    let end = find(["\\", next == "(" ? ")" : "]"], in: all, from: index + 2).map { $0 + 2 }
                    add(until: end ?? (isComplete ? index + 2 : .max))
                } else {
                    add(until: index + 2)
                }
            case "$":
                let length = min(run(at: index), 2)
                let mark = [Character](repeating: "$", count: length)
                // The letters around it tell math from prices.
                if let end = find(mark, in: all, from: index + length),
                   InlineMath.pieces(String(all[max(index - 1, 0)..<min(end + length + 1, all.count)])).contains(where: { if case .math = $0 { true } else { false } }) {
                    add(until: end + length)
                } else if !isComplete, find(mark, in: all, from: index + length) == nil,
                          at(index + length)?.isNumber != true || !all[(index + length)...].contains(where: \.isWhitespace) {
                    // "$5 or" is a price, but "$5" could still become anything.
                    add(until: .max)
                } else {
                    add(until: index + length)
                }
            case "`":
                let length = run(at: index)
                let start = index + length
                var end = start
                while end < all.count, all[end] != "`" || run(at: end) != length { end += all[end] == "`" ? run(at: end) : 1 }
                if end < all.count || !isComplete, end + length > typed.count, start < typed.count {
                    let code = String(all[start..<min(end, typed.count)])
                    if !code.allSatisfy(\.isWhitespace) { result += String(repeating: "`", count: length) + code + String(repeating: "`", count: length) }
                    index = typed.count
                } else {
                    add(until: end < all.count || !isComplete ? end + length : start)
                }
            case "[":
                guard let (label, end) = link(in: all, at: index, isComplete: isComplete), end > typed.count else {
                    add(until: index + 1)
                    continue
                }
                // Only its words until the address is complete.
                result += String(all[(index + 1)..<max(index + 1, min(label, typed.count))])
                index = typed.count
            case "*", "_", "~":
                let length = run(at: index)
                let (start, end) = (index, index + length)
                add(until: end)
                guard end <= typed.count, length <= 3, character != "~" || length == 2 else { continue }
                let isInWord = at(start - 1).map { $0.isLetter || $0.isNumber } ?? false
                let same = open.filter { $0.mark.first == character }
                if let match = open.lastIndex(where: { $0.mark.first == character && $0.mark.count == length }) {
                    open.removeSubrange(match...)
                } else if !same.isEmpty, same.reduce(0, { $0 + $1.mark.count }) == length {
                    open.removeAll { $0.mark.first == character }
                } else if let next = at(end), !next.isWhitespace,
                          character != "_" || !isInWord,
                          // One star alone may be a multiplication sign.
                          length > 1 || !isComplete && !isInWord || all[(end + 1)...].indices.contains(where: { all[$0] == character && !all[$0 - 1].isWhitespace }) {
                    open.append((String(repeating: character, count: length), result.count))
                }
            default:
                result.append(character)
                index += 1
            }
        }
        for (mark, start) in open.reversed() {
            while result.last?.isWhitespace == true { result.removeLast() }
            if result.count <= start { result.removeLast(min(mark.count, result.count)) } else { result += mark }
        }
        return result
    }

    private static func find(_ mark: [Character], in all: [Character], from start: Int) -> Int? {
        var at = start
        while at + mark.count <= all.count {
            if all[at..<at + mark.count].elementsEqual(mark) { return at }
            at += all[at] == "\\" ? 2 : 1
        }
        return nil
    }

    /// Where the words and the whole of "[words](address)" end.
    private static func link(in all: [Character], at start: Int, isComplete: Bool) -> (label: Int, end: Int)? {
        guard let label = all[start...].firstIndex(of: "]") else { return isComplete ? nil : (.max, .max) }
        guard label + 1 < all.count else { return isComplete ? nil : (label, .max) }
        guard all[label + 1] == "(" else { return nil }
        if let end = all[label...].firstIndex(of: ")") { return (label, end + 1) }
        return isComplete ? nil : (label, .max)
    }
}
