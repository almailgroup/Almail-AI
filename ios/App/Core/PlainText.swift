import Foundation

enum PlainText {
    /// Whether the text is mainly in Arabic, Hebrew or another right-to-left script.
    /// Names and terms are often in Latin letters, so those count for half, and code not at all.
    static func isRightToLeft(_ text: String) -> Bool {
        var (right, left) = (0, 0)
        let prose = text.replacingOccurrences(of: "```[\\s\\S]*?(```|$)|`[^`\n]*`", with: "", options: .regularExpression)
        for scalar in prose.unicodeScalars.prefix(1000) {
            switch scalar.value {
            case 0x590...0x8FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFC: right += 1
            case 0x41...0x5A, 0x61...0x7A, 0xC0...0x24F, 0x370...0x52F: left += 1
            default: break
            }
        }
        return right * 2 > left
    }

    /// A reply as it should be read out: no symbols, and no code.
    static func spoken(_ markdown: String, codeBlock: String) -> String {
        lines(Markdown.blocks(markdown), codeBlock: codeBlock).filter { $0.contains { $0.isLetter || $0.isNumber } }.joined(separator: "\n")
    }

    private static func lines(_ blocks: [MarkdownBlock], codeBlock: String) -> [String] {
        blocks.flatMap { block -> [String] in
            switch block {
            case .heading(_, let text), .paragraph(let text): [inline(text)]
            case .code: [codeBlock]
            case .math(let tex): [ReadableMath.text(tex)]
            case .list(let items): items.flatMap { lines($0.blocks, codeBlock: codeBlock) }
            case .quote(let blocks): lines(blocks, codeBlock: codeBlock)
            case .table(let table): ([table.header] + table.rows).map { $0.map(inline).joined(separator: ", ") }
            case .rule: []
            }
        }
    }

    /// The words of a sentence without its Markdown.
    static func inline(_ text: String) -> String {
        InlineMath.pieces(text).map { piece in
            switch piece {
            case .math(let tex): ReadableMath.text(tex)
            case .text(let text):
                text.replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
                    .replacingOccurrences(of: #"\\([^A-Za-z0-9\s])"#, with: "$1", options: .regularExpression)
                    .replacingOccurrences(of: #"\*\*|__|~~|`|(?<!\w)[*_]|[*_](?!\w)"#, with: "", options: .regularExpression)
            }
        }
        .joined()
    }
}
