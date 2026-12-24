import Foundation

/// Reads the words out of Word, Excel and PowerPoint files, on the device.
/// They are zip files of XML, so this unpacks the parts that hold words.
enum OfficeText {
    enum Problem: Error {
        case damaged, tooBig, unknown
    }

    static func read(_ data: Data) throws -> String {
        let archive = try Archive(data)
        if let document = try archive.page("word/document.xml") { return word(document) }
        if let book = try archive.page("xl/workbook.xml") { return try excel(book, archive) }
        if let show = try archive.page("ppt/presentation.xml") { return try powerPoint(show, archive) }
        throw Problem.unknown
    }

    // MARK: Word

    private static func word(_ document: Node) -> String {
        document.first("body").map { wordBlocks($0).joined(separator: "\n\n") } ?? ""
    }

    private static func wordBlocks(_ parent: Node) -> [String] {
        parent.children.flatMap { node -> [String] in
            switch node.name {
            case "p":
                let words = wordParagraph(node)
                return words.allSatisfy(\.isWhitespace) ? [] : [words]
            case "tbl":
                return [node.children("tr").map { row in
                    row.children("tc").map { oneLine(wordBlocks($0).joined(separator: " ")) }.joined(separator: "\t")
                }.joined(separator: "\n")]
            // Wrappers, such as content controls, hold more of the same.
            case "sdt", "sdtContent", "customXml", "ins": return wordBlocks(node)
            default: return []
            }
        }
    }

    private static func wordParagraph(_ node: Node) -> String {
        node.children.map { child in
            switch child.name {
            case "t": child.text
            case "tab": "\t"
            case "br", "cr": "\n"
            // Deleted text, and the older duplicate that some shapes carry.
            case "del", "moveFrom", "Fallback", "pPr", "rPr": ""
            default: wordParagraph(child)
            }
        }.joined()
    }

    // MARK: Excel

    private static func excel(_ book: Node, _ archive: Archive) throws -> String {
        let links = try archive.links(of: "xl/workbook.xml")
        let strings = try archive.page("xl/sharedStrings.xml")?.all("si").map(richText) ?? []
        let dates = try dateStyles(archive)
        let starts1904 = ["1", "true"].contains(book.first("workbookPr")?.attributes["date1904"] ?? "")
        return try book.all("sheet").compactMap { sheet -> String? in
            guard let path = links[sheet.attributes["r:id"] ?? ""], let page = try archive.page(path) else { return nil }
            let rows = page.all("row").map { row -> String in
                var cells: [String] = []
                for cell in row.children("c") {
                    // Empty cells are left out of the file, so the address says where this goes.
                    let column = columnNumber(cell.attributes["r"] ?? "")
                    while cells.count < min(column, 1000) { cells.append("") }
                    cells.append(oneLine(value(of: cell, strings, dates, starts1904)))
                }
                while cells.last?.isEmpty == true { cells.removeLast() }
                return cells.joined(separator: "\t")
            }
            .filter { !$0.isEmpty }
            return rows.isEmpty ? nil : "Sheet: \(sheet.attributes["name"] ?? "")\n" + rows.joined(separator: "\n")
        }
        .joined(separator: "\n\n")
    }

    private static func value(of cell: Node, _ strings: [String], _ dates: Set<Int>, _ starts1904: Bool) -> String {
        let value = cell.children("v").first?.text ?? ""
        switch cell.attributes["t"] {
        case "s": return Int(value).flatMap { strings.indices.contains($0) ? strings[$0] : nil } ?? ""
        case "inlineStr": return richText(cell)
        case "b": return value == "1" ? "TRUE" : "FALSE"
        case nil, "n":
            guard let number = Double(value) else { return value }
            if dates.contains(Int(cell.attributes["s"] ?? "0") ?? 0) { return date(number + (starts1904 ? 1462 : 0)) }
            // Excel stores 0.3 as 0.30000000000000004, and shows 15 digits.
            return String(format: "%.15g", number)
        default: return value
        }
    }

    /// Text, without the pronunciation hints some languages add.
    private static func richText(_ node: Node) -> String {
        node.children.map { $0.name == "t" ? $0.text : $0.name == "rPh" ? "" : richText($0) }.joined()
    }

    private static func columnNumber(_ address: String) -> Int {
        address.unicodeScalars.prefix { (65...90).contains($0.value) }.prefix(3).reduce(0) { $0 * 26 + Int($1.value) - 64 } - 1
    }

    /// Dates are stored as plain numbers. Only the cell's style says otherwise.
    private static func dateStyles(_ archive: Archive) throws -> Set<Int> {
        guard let page = try archive.page("xl/styles.xml") else { return [] }
        let custom = Dictionary(page.all("numFmt").map { ($0.attributes["numFmtId"] ?? "", $0.attributes["formatCode"] ?? "") }, uniquingKeysWith: { $1 })
        let styles = page.first("cellXfs")?.children("xf") ?? []
        return Set(styles.indices.filter { index in
            let id = styles[index].attributes["numFmtId"] ?? ""
            guard let code = custom[id] else { return Int(id).map { (14...22).contains($0) || (45...47).contains($0) } ?? false }
            // Colours and literal words in a format aren't date letters.
            let letters = code.replacingOccurrences(of: #""[^"]*"|\[[^\]]*\]|\\."#, with: "", options: .regularExpression)
            return letters.range(of: "[ymdhs]", options: [.regularExpression, .caseInsensitive]) != nil
        })
    }

    private static func date(_ days: Double) -> String {
        let text = Date(timeIntervalSince1970: ((days - 25569) * 86400).rounded()).formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).dateTimeSeparator(.space))
        let parts = text.split(separator: " ")
        guard parts.count == 2 else { return text }
        return days < 1 ? String(parts[1]) : parts[1] == "00:00:00" ? String(parts[0]) : text
    }

    // MARK: PowerPoint

    private static func powerPoint(_ show: Node, _ archive: Archive) throws -> String {
        let links = try archive.links(of: "ppt/presentation.xml")
        return try show.all("sldId").enumerated().compactMap { index, slide -> String? in
            guard let path = links[slide.attributes["r:id"] ?? ""], let page = try archive.page(path) else { return nil }
            let notes = try archive.links(of: path).values.first { $0.contains("notesSlides/") }.flatMap { try archive.page($0) }
            let words = slideLines(page).joined(separator: "\n")
            let notesWords = notes.map { slideLines($0).joined(separator: "\n") } ?? ""
            guard !words.isEmpty || !notesWords.isEmpty else { return nil }
            return "Slide \(index + 1)\n\(words)" + (notesWords.isEmpty ? "" : "\nNotes: \(notesWords)")
        }
        .joined(separator: "\n\n")
    }

    /// One line for each paragraph, and for each row of a table.
    private static func slideLines(_ node: Node) -> [String] {
        node.children.flatMap { child -> [String] in
            switch child.name {
            case "p": [slideWords(child)]
            case "tr": [child.children("tc").map { oneLine(slideWords($0)) }.joined(separator: "\t")]
            default: slideLines(child)
            }
        }
        .filter { !$0.allSatisfy(\.isWhitespace) }
    }

    /// Leaves out fields, which are slide numbers and dates.
    private static func slideWords(_ node: Node) -> String {
        node.children.map { $0.name == "t" ? $0.text : $0.name == "fld" ? "" : slideWords($0) }.joined()
    }

    private static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

/// A piece of XML, named without its prefix.
final class Node {
    let name: String
    let attributes: [String: String]
    fileprivate(set) var children: [Node] = []
    fileprivate(set) var text = ""

    init(name: String, attributes: [String: String]) {
        self.name = name.split(separator: ":").last.map(String.init) ?? name
        self.attributes = attributes
    }

    func children(_ name: String) -> [Node] { children.filter { $0.name == name } }
    func all(_ name: String) -> [Node] { children.flatMap { ($0.name == name ? [$0] : []) + $0.all(name) } }
    func first(_ name: String) -> Node? {
        for child in children {
            if child.name == name { return child }
            if let found = child.first(name) { return found }
        }
        return nil
    }

    static func read(_ data: Data) throws -> Node {
        let builder = Builder()
        let parser = XMLParser(data: data)
        parser.delegate = builder
        guard parser.parse(), let root = builder.root.children.first else { throw OfficeText.Problem.damaged }
        return root
    }

    private final class Builder: NSObject, XMLParserDelegate {
        let root = Node(name: "", attributes: [:])
        private lazy var open = [root]

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            // Real files are nowhere near this deep.
            guard open.count < 400 else { return parser.abortParsing() }
            let node = Node(name: name, attributes: attributes)
            open[open.count - 1].children.append(node)
            open.append(node)
        }

        func parser(_ parser: XMLParser, foundCharacters text: String) { open[open.count - 1].text += text }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) { open.removeLast() }
    }
}

/// Just enough of the zip format to read an Office file.
struct Archive {
    private struct Entry {
        var offset: Int
        var packed: Int
        var unpacked: Int
        var method: Int
    }

    /// Stops a small file that unpacks into an enormous one.
    private static let maxUnpacked = 80 * 1024 * 1024
    private let bytes: [UInt8]
    private var entries: [String: Entry] = [:]

    init(_ data: Data) throws {
        bytes = Array(data)
        // The list of contents is at the end, before a comment that may be up to 64 KB.
        guard bytes.count > 22, let end = stride(from: bytes.count - 22, through: max(0, bytes.count - 65_557), by: -1).first(where: { number($0, 4) == 0x0605_4B50 }) else {
            throw OfficeText.Problem.damaged
        }
        var at = number(end + 16, 4)
        for _ in 0..<number(end + 10, 2) {
            guard number(at, 4) == 0x0201_4B50 else { throw OfficeText.Problem.damaged }
            let (nameLength, extra, comment) = (number(at + 28, 2), number(at + 30, 2), number(at + 32, 2))
            guard at + 46 + nameLength <= bytes.count else { throw OfficeText.Problem.damaged }
            let name = String(decoding: bytes[at + 46..<at + 46 + nameLength], as: UTF8.self)
            entries[name] = Entry(offset: number(at + 42, 4), packed: number(at + 20, 4), unpacked: number(at + 24, 4), method: number(at + 10, 2))
            at += 46 + nameLength + extra + comment
        }
        let total = entries.filter { $0.key.hasSuffix(".xml") }.reduce(0) { $0 + $1.value.unpacked }
        guard total <= Self.maxUnpacked else { throw OfficeText.Problem.tooBig }
    }

    /// Zero past the end, which then fails a check.
    private func number(_ at: Int, _ count: Int) -> Int {
        guard at >= 0, at + count <= bytes.count else { return 0 }
        return (0..<count).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) }
    }

    func page(_ path: String) throws -> Node? {
        guard let entry = entries[path] else { return nil }
        let start = entry.offset + 30 + number(entry.offset + 26, 2) + number(entry.offset + 28, 2)
        guard number(entry.offset, 4) == 0x0403_4B50, start + entry.packed <= bytes.count else { throw OfficeText.Problem.damaged }
        let packed = Data(bytes[start..<start + entry.packed])
        switch entry.method {
        case 0: return try Node.read(packed)
        case 8: return try Node.read((packed as NSData).decompressed(using: .zlib) as Data)
        default: throw OfficeText.Problem.damaged
        }
    }

    /// The files a part links to, by link id.
    func links(of path: String) throws -> [String: String] {
        let folder = (path as NSString).deletingLastPathComponent
        let page = try page("\(folder)/_rels/\((path as NSString).lastPathComponent).rels")
        return Dictionary((page?.all("Relationship") ?? []).map { link in
            let target = link.attributes["Target"] ?? ""
            let full = target.hasPrefix("/") ? target : "/\(folder)/\(target)"
            return (link.attributes["Id"] ?? "", String((full as NSString).standardizingPath.dropFirst()))
        }, uniquingKeysWith: { $1 })
    }
}
