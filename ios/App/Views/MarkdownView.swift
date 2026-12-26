import SwiftUI

/// A reply, laid out as headings, lists, tables, code and math.
struct MarkdownView: View {
    var markdown: String
    /// Still being written.
    var isArriving = false

    var body: some View {
        BlocksView(blocks: isArriving ? Markdown.blocks(markdown) : ReadyText.blocks(markdown))
            .environment(\.isArriving, isArriving)
            .textSelection(.enabled)
    }
}

private struct BlocksView: View {
    var blocks: [MarkdownBlock]
    var spacing: CGFloat = 14
    @Environment(\.isArriving) private var isArriving

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                // Only the last one is still growing.
                BlockView(block: block).environment(\.isArriving, isArriving && index == blocks.count - 1)
            }
        }
    }
}

private struct BlockView: View {
    var block: MarkdownBlock
    @Environment(\.isArriving) private var isArriving

    private func styled(_ text: String) -> AttributedString { isArriving ? InlineText.styled(text) : ReadyText.styled(text) }

    var body: some View {
        switch block {
        case .heading(let level, let text):
            ArrivingText(styled(text))
                .font([Font.title2, .title3, .headline][min(level, 3) - 1].weight(.semibold))
                .padding(.top, 4)
                .modifier(WholeText())
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            ArrivingText(styled(text)).lineSpacing(4.5).modifier(WholeText())
        case .code(let language, let text):
            CodeView(language: language, text: text).entrance(when: isArriving)
        case .math(let tex):
            ScrollView(.horizontal) {
                Text(InlineText.math(tex, size: .title3)).lineSpacing(6).padding(.vertical, 4).fixedSize()
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .environment(\.layoutDirection, .leftToRight)
        case .list(let items):
            ListView(items: items)
        case .quote(let blocks):
            HStack(spacing: 12) {
                Capsule().fill(.tertiary).frame(width: 3)
                BlocksView(blocks: blocks).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .table(let table):
            TableView(table: table).entrance(when: isArriving)
        case .rule:
            Divider()
        }
    }
}

/// What has been worked out before, so that it isn't worked out again each time a message comes into view.
@MainActor
enum ReadyText {
    private final class Blocks { let value: [MarkdownBlock]; init(_ value: [MarkdownBlock]) { self.value = value } }
    private final class Styled { let value: AttributedString; init(_ value: AttributedString) { self.value = value } }
    // These empty themselves when memory is short.
    private static let allBlocks = NSCache<NSString, Blocks>()
    private static let allStyled = NSCache<NSString, Styled>()

    /// Works out a reply ahead of time, so that it's ready when it comes into view.
    static func prepare(_ markdown: String) { prepare(blocks(markdown)) }

    private static func prepare(_ blocks: [MarkdownBlock]) {
        for block in blocks {
            switch block {
            case .heading(_, let text), .paragraph(let text): _ = styled(text)
            case .quote(let blocks): prepare(blocks)
            default: break
            }
        }
    }

    static func blocks(_ markdown: String) -> [MarkdownBlock] {
        if let ready = allBlocks.object(forKey: markdown as NSString) { return ready.value }
        let value = Markdown.blocks(markdown)
        allBlocks.setObject(Blocks(value), forKey: markdown as NSString)
        return value
    }

    static func styled(_ markdown: String) -> AttributedString {
        // Links have the color of the background.
        let key = "\(ChatStore.shared.settings.backdrop.rawValue) \(ChatStore.shared.settings.tint.rawValue) \(markdown)" as NSString
        if let ready = allStyled.object(forKey: key) { return ready.value }
        let value = InlineText.styled(markdown)
        allStyled.setObject(Styled(value), forKey: key)
        return value
    }
}

/// Takes the whole width and as many lines as it needs.
/// Without this, iOS 27 can keep the width a line had while it was being written, and cut off its last words.
private struct WholeText: ViewModifier {
    func body(content: Content) -> some View {
        content.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ListView: View {
    var items: [MarkdownItem]
    @Environment(\.isArriving) private var isArriving
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    marker(item.marker).textSelection(.disabled)
                    BlocksView(blocks: item.blocks, spacing: 7).environment(\.isArriving, isArriving && index == items.count - 1)
                }
                // VoiceOver reads the number and its line together, but goes through longer items part by part.
                .accessibilityElement(children: item.blocks.count == 1 ? .combine : .contain)
            }
        }
    }

    @ViewBuilder
    private func marker(_ marker: MarkdownItem.Marker) -> some View {
        switch marker {
        case .bullet: Text(verbatim: "•").foregroundStyle(.secondary).accessibilityHidden(true)
        case .number(let number): Text(verbatim: (direction == .rightToLeft ? "\u{200F}" : "") + "\(number).").monospacedDigit().foregroundStyle(.secondary)
        case .task(let done): Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(.secondary).accessibilityLabel(done ? "Done" : "Not done")
        }
    }
}

private struct CodeView: View {
    var language: String
    var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: language).font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                Spacer()
                CopyButton(text: text).font(.caption).foregroundStyle(.secondary).buttonStyle(.plain)
            }
            .padding(.leading, 14)
            .padding(.trailing, 4)
            .frame(minHeight: 40)
            ScrollView(.horizontal) {
                ArrivingText(AttributedString(text)).font(.callout.monospaced()).padding([.horizontal, .bottom], 14).fixedSize()
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
        .background(Color.card.opacity(0.85), in: .rect(cornerRadius: 18))
        .clipShape(.rect(cornerRadius: 18))
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct TableView: View {
    var table: MarkdownTable
    @State private var isCutOff = false

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                row(table.header, isHeader: true)
                ForEach(Array(table.rows.enumerated()), id: \.offset) { _, cells in
                    Divider().gridCellUnsizedAxes(.horizontal)
                    row(cells, isHeader: false)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollIndicatorsFlash(onAppear: true)
        // A fading edge shows that there's more to the side.
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentSize.width - geometry.visibleRect.maxX > 4
        } action: { isCutOff = $1 }
        .mask {
            HStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, isCutOff ? .clear : .black], startPoint: .leading, endPoint: .trailing).frame(width: 32)
            }
        }
        .background(Color.card.opacity(0.85), in: .rect(cornerRadius: 18))
        // VoiceOver reads a row at a time, with the name of each column.
        .accessibilityHidden(true)
        .overlay {
            VStack(spacing: 0) {
                Color.clear
                ForEach(Array(spokenRows.enumerated()), id: \.offset) { _, row in
                    Color.clear.accessibilityElement().accessibilityLabel(row)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private var spokenRows: [String] {
        let names = table.header.map(PlainText.inline)
        return table.rows.map { cells in
            cells.enumerated().map { index, cell in
                let name = index < names.count ? names[index] : ""
                return name.isEmpty ? PlainText.inline(cell) : "\(name): \(PlainText.inline(cell))"
            }
            .joined(separator: ", ")
        }
    }

    private func alignment(of column: Int) -> HorizontalAlignment {
        switch table.alignments[column] {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    private func row(_ cells: [String], isHeader: Bool) -> some View {
        GridRow {
            ForEach(Array(cells.enumerated()), id: \.offset) { index, cell in
                Text(ReadyText.styled(cell))
                    .font(isHeader ? .subheadline.weight(.semibold) : .subheadline)
                    .frame(maxWidth: 240, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .gridColumnAlignment(alignment(of: index))
            }
        }
    }
}

/// Bold, links, code and math inside a sentence.
@MainActor
enum InlineText {
    static func styled(_ markdown: String) -> AttributedString {
        // Math is set aside while the rest is read, because bold may run across it.
        var math: [String] = []
        let text = InlineMath.pieces(markdown).map { piece -> String in
            switch piece {
            case .text(let text): return text
            case .math(let tex):
                math.append(tex)
                return String(placeholder(math.count - 1))
            }
        }
        .joined()
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        var result = (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
        for run in result.runs {
            if run.inlinePresentationIntent?.contains(.code) == true { result[run.range].backgroundColor = Color.primary.opacity(0.09) }
            if run.link != nil { result[run.range].foregroundColor = Color.highlight }
        }
        for (index, tex) in math.enumerated().reversed() {
            if let range = result.range(of: String(placeholder(index))) { result.replaceSubrange(range, with: self.math(tex, size: .body)) }
        }
        return result
    }

    static func math(_ tex: String, size: Font.TextStyle) -> AttributedString {
        ReadableMath.runs(tex, usesSmallCharacters: false).reduce(into: AttributedString()) { result, run in
            var part = AttributedString(run.text)
            part.font = .system(run.level == 0 ? size : size == .body ? .caption : .footnote, design: .serif)
            if run.level != 0 { part.baselineOffset = CGFloat(run.level) * (run.level > 0 ? 7 : 4) }
            result += part
        }
    }

    /// Characters set aside for private use, which text never contains.
    private static func placeholder(_ index: Int) -> Character {
        Character(UnicodeScalar(UInt32(0xF0000 + index)) ?? " ")
    }
}
