import Foundation

/// One piece of a reply, from top to bottom.
indirect enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case code(language: String, text: String)
    case math(String)
    case list([MarkdownItem])
    case quote([MarkdownBlock])
    case table(MarkdownTable)
    case rule
}

struct MarkdownItem: Equatable, Sendable {
    enum Marker: Equatable, Sendable {
        case bullet
        case number(Int)
        case task(done: Bool)
    }

    var marker: Marker
    var blocks: [MarkdownBlock]
}

struct MarkdownTable: Equatable, Sendable {
    enum Alignment: Sendable {
        case leading, center, trailing
    }

    var alignments: [Alignment]
    var header: [String]
    var rows: [[String]]
}

/// Splits Markdown into blocks. It is forgiving, because models indent loosely
/// and because it also has to read half-written replies as they arrive.
enum Markdown {
    static func blocks(_ markdown: String) -> [MarkdownBlock] {
        blocks(markdown.replacing("\r\n", with: "\n").replacing("\t", with: "    ").components(separatedBy: "\n"), depth: 0)
    }

    private static func blocks(_ lines: [String], depth: Int) -> [MarkdownBlock] {
        guard depth < 12 else { return [.paragraph(lines.joined(separator: "\n"))] }
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var index = 0

        func endParagraph() {
            let text = paragraph.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { blocks.append(.paragraph(text)) }
            paragraph = []
        }

        while index < lines.count {
            let line = lines[index]
            let bare = line.trimmingCharacters(in: .whitespaces)
            if bare.isEmpty {
                endParagraph()
                index += 1
            } else if let fence = Fence(bare) {
                endParagraph()
                let indent = line.leadingSpaces
                index += 1
                var code: [String] = []
                while index < lines.count, !fence.closes(lines[index]) {
                    code.append(lines[index].removingIndent(indent))
                    index += 1
                }
                index += 1
                blocks.append(.code(language: fence.language, text: code.joined(separator: "\n")))
            } else if let (tex, next, rest) = mathBlock(lines, at: index) {
                endParagraph()
                blocks.append(.math(tex))
                index = next
                if !rest.isEmpty { paragraph.append(rest) }
            } else if let heading = heading(bare) {
                endParagraph()
                blocks.append(heading)
                index += 1
            } else if isRule(bare) {
                endParagraph()
                blocks.append(.rule)
                index += 1
            } else if bare.hasPrefix(">") {
                endParagraph()
                var quoted: [String] = []
                while index < lines.count {
                    let line = lines[index].trimmingCharacters(in: .whitespaces)
                    guard line.hasPrefix(">") else { break }
                    let rest = line.dropFirst()
                    quoted.append(String(rest.hasPrefix(" ") ? rest.dropFirst() : rest))
                    index += 1
                }
                blocks.append(.quote(self.blocks(quoted, depth: depth + 1)))
            } else if let (table, next) = table(lines, at: index) {
                endParagraph()
                blocks.append(.table(table))
                index = next
            } else if let first = ListMarker(line), paragraph.isEmpty || first.canInterrupt {
                endParagraph()
                let (items, next) = list(lines, at: index, like: first, depth: depth)
                blocks.append(.list(items))
                index = next
            } else {
                paragraph.append(bare)
                index += 1
            }
        }
        endParagraph()
        return blocks
    }

    // MARK: Lists

    private struct ListMarker {
        var indent: Int
        var number: Int?
        /// Where the words begin.
        var width: Int
        var text: String

        /// A paragraph that wraps onto "1984. was a year" isn't the start of a list.
        var canInterrupt: Bool { number == nil || number == 1 }

        init?(_ line: String) {
            indent = line.leadingSpaces
            let rest = line.dropFirst(indent)
            let mark: Substring
            if let first = rest.first, "-*+•".contains(first) {
                mark = rest.prefix(1)
            } else {
                let digits = rest.prefix { $0.isASCII && $0.isNumber }
                guard (1...9).contains(digits.count), let end = rest.dropFirst(digits.count).first, end == "." || end == ")" else { return nil }
                number = Int(digits)
                mark = rest.prefix(digits.count + 1)
            }
            let after = rest.dropFirst(mark.count)
            guard after.isEmpty || after.hasPrefix(" ") else { return nil }
            let words = after.drop { $0 == " " }
            // Five or more spaces would be code, which nobody means here.
            width = indent + mark.count + max(1, after.count - words.count)
            text = String(words)
        }
    }

    private static func list(_ lines: [String], at start: Int, like first: ListMarker, depth: Int) -> ([MarkdownItem], Int) {
        var items: [MarkdownItem] = []
        var index = start
        while index < lines.count, let marker = ListMarker(lines[index]),
              marker.indent < first.width, (marker.number == nil) == (first.number == nil), !isRule(lines[index].trimmingCharacters(in: .whitespaces)) {
            var content = [marker.text]
            var fence = Fence(marker.text)
            var afterBlank = false
            index += 1
            while index < lines.count {
                let line = lines[index]
                let isBlank = line.allSatisfy { $0 == " " }
                let indent = line.leadingSpaces
                if let open = fence {
                    if open.closes(line) { fence = nil }
                } else if isBlank {
                    afterBlank = true
                } else if indent <= marker.indent {
                    // Unindented: another item, another block, or the wrapped end of this one.
                    if afterBlank || ListMarker(line) != nil || startsBlock(line) { break }
                } else if afterBlank, indent < marker.width, indent < 2 {
                    break
                } else {
                    // The next item of this list, a space or two out of line.
                    if indent < marker.width, let next = ListMarker(line), (next.number == nil) == (marker.number == nil), marker.number != nil || indent < marker.indent + 2 { break }
                    fence = Fence(line.trimmingCharacters(in: .whitespaces))
                }
                if !isBlank { afterBlank = false }
                content.append(line.removingIndent(marker.width))
                index += 1
            }
            var kind: MarkdownItem.Marker = marker.number.map { .number($0) } ?? .bullet
            for (mark, done) in [("[ ] ", false), ("[x] ", true), ("[X] ", true)] where content[0].hasPrefix(mark) {
                kind = .task(done: done)
                content[0].removeFirst(mark.count)
            }
            items.append(MarkdownItem(marker: kind, blocks: blocks(content, depth: depth + 1)))
        }
        // "1. 1. 1." is how Markdown lets people write a list that numbers itself.
        for index in items.indices.dropFirst() {
            if case .number(let before) = items[index - 1].marker, case .number(let own) = items[index].marker, own <= before {
                items[index].marker = .number(before + 1)
            }
        }
        return (items, index)
    }

    private static func startsBlock(_ line: String) -> Bool {
        let bare = line.trimmingCharacters(in: .whitespaces)
        return Fence(bare) != nil || heading(bare) != nil || isRule(bare) || bare.hasPrefix(">")
    }

    // MARK: Single lines

    private struct Fence {
        var mark: Character
        var length: Int
        var language: String

        init?(_ bare: String) {
            guard let mark = bare.first, mark == "`" || mark == "~" else { return nil }
            length = bare.prefix { $0 == mark }.count
            let info = bare.dropFirst(length).trimmingCharacters(in: .whitespaces)
            guard length >= 3, !info.contains("`") else { return nil }
            self.mark = mark
            language = info.split(separator: " ").first.map(String.init) ?? ""
        }

        func closes(_ line: String) -> Bool {
            let bare = line.trimmingCharacters(in: .whitespaces)
            return bare.count >= length && bare.allSatisfy { $0 == mark }
        }
    }

    private static func heading(_ bare: String) -> MarkdownBlock? {
        let level = bare.prefix { $0 == "#" }.count
        guard (1...6).contains(level) else { return nil }
        let rest = bare.dropFirst(level)
        guard rest.isEmpty || rest.hasPrefix(" ") else { return nil }
        var text = rest.trimmingCharacters(in: .whitespaces)
        if let end = text.range(of: " #+$", options: .regularExpression) { text.removeSubrange(end) }
        return .heading(level: level, text: text)
    }

    private static func isRule(_ bare: String) -> Bool {
        let marks = bare.filter { $0 != " " }
        guard marks.count >= 3, let first = marks.first, "-*_".contains(first) else { return false }
        return marks.allSatisfy { $0 == first }
    }

    // MARK: Tables

    private static func table(_ lines: [String], at start: Int) -> (MarkdownTable, Int)? {
        guard start + 1 < lines.count, lines[start].contains("|") else { return nil }
        let header = cells(lines[start])
        let marks = cells(lines[start + 1])
        guard marks.count == header.count, lines[start + 1].contains("-"),
              marks.allSatisfy({ $0.range(of: "^:?-+:?$", options: .regularExpression) != nil }) else { return nil }
        let alignments = marks.map { mark -> MarkdownTable.Alignment in
            guard mark.hasSuffix(":") else { return .leading }
            return mark.hasPrefix(":") ? .center : .trailing
        }
        var rows: [[String]] = []
        var index = start + 2
        while index < lines.count, lines[index].contains("|") {
            let row = cells(lines[index])
            rows.append((0..<header.count).map { $0 < row.count ? row[$0] : "" })
            index += 1
        }
        return (MarkdownTable(alignments: alignments, header: header, rows: rows), index)
    }

    /// Splits on "|", except where it's escaped or inside code.
    private static func cells(_ line: String) -> [String] {
        var line = Substring(line.trimmingCharacters(in: .whitespaces))
        if line.hasPrefix("|") { line = line.dropFirst() }
        var cells = [""]
        var inCode = false
        var escaped = false
        for character in line {
            if character == "|", !inCode || escaped {
                if escaped {
                    cells[cells.count - 1].removeLast()
                    cells[cells.count - 1].append("|")
                } else {
                    cells.append("")
                }
            } else {
                if character == "`", !escaped { inCode.toggle() }
                cells[cells.count - 1].append(character)
            }
            escaped = character == "\\" && !escaped
        }
        if line.hasSuffix("|"), cells.count > 1, cells.last?.isEmpty == true { cells.removeLast() }
        return cells.map { $0.trimmingCharacters(in: .whitespaces).replacing("<br>", with: "\n") }
    }

    // MARK: Math

    /// Math on lines of its own, between $$ and $$ or \[ and \].
    private static func mathBlock(_ lines: [String], at start: Int) -> (tex: String, next: Int, rest: String)? {
        let first = lines[start].trimmingCharacters(in: .whitespaces)
        guard let (open, close) = [("$$", "$$"), ("\\[", "\\]")].first(where: { first.hasPrefix($0.0) }) else { return nil }
        var body = ""
        var line = Substring(first).dropFirst(open.count)
        var index = start
        while true {
            if let end = line.range(of: close) {
                body += line[..<end.lowerBound]
                let tex = body.trimmingCharacters(in: .whitespacesAndNewlines)
                let rest = line[end.upperBound...].trimmingCharacters(in: .whitespaces)
                // Words on the same line mean the math is part of the sentence.
                guard !tex.isEmpty, !isWords(tex), rest.isEmpty || index > start else { return nil }
                return (tex, index + 1, rest)
            }
            body += line + "\n"
            index += 1
            guard index < lines.count else { break }
            line = Substring(lines[index])
        }
        // Still being written. Only certain if the mark is alone on its line.
        guard first == open else { return nil }
        return (body.trimmingCharacters(in: .whitespacesAndNewlines), lines.count, "")
    }

    /// "\[Your name\]" is a blank to fill in, not math.
    static func isWords(_ tex: String) -> Bool {
        tex.range(of: "^(?=.*\\p{L}{3})[\\p{L}\\p{M}\\s,.'-]+$", options: .regularExpression) != nil
    }
}

extension String {
    fileprivate var leadingSpaces: Int { prefix { $0 == " " }.count }

    fileprivate func removingIndent(_ count: Int) -> String {
        String(dropFirst(Swift.min(count, leadingSpaces)))
    }
}
