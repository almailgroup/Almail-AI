import Testing
@testable import AlmailAI

struct MarkdownTests {
    @Test func readsTheCommonBlocks() {
        let text = """
            ## Plan ##
            First line
            second line

            ---
            > Quoted
            > - inside

            ```swift
            let a = 1

            # not a heading
            ```
            After
            """
        #expect(Markdown.blocks(text) == [
            .heading(level: 2, text: "Plan"),
            .paragraph("First line\nsecond line"),
            .rule,
            .quote([.paragraph("Quoted"), .list([.init(marker: .bullet, blocks: [.paragraph("inside")])])]),
            .code(language: "swift", text: "let a = 1\n\n# not a heading"),
            .paragraph("After"),
        ])
    }

    @Test func readsNestedLists() {
        let text = """
            1. One
               - a
               - b
                 still b
            2. Two

               More of two
               ```sh
               ls
                 -a
               ```
            - [x] Done
            - [ ] Not yet
            """
        #expect(Markdown.blocks(text) == [
            .list([
                .init(marker: .number(1), blocks: [
                    .paragraph("One"),
                    .list([.init(marker: .bullet, blocks: [.paragraph("a")]), .init(marker: .bullet, blocks: [.paragraph("b\nstill b")])]),
                ]),
                .init(marker: .number(2), blocks: [.paragraph("Two"), .paragraph("More of two"), .code(language: "sh", text: "ls\n  -a")]),
            ]),
            .list([.init(marker: .task(done: true), blocks: [.paragraph("Done")]), .init(marker: .task(done: false), blocks: [.paragraph("Not yet")])]),
        ])
    }

    @Test(arguments: ["- a\n- b\n\n- c", "* a\n* b\n* c", " - a\n - b\n - c"])
    func keepsLooseListsTogether(text: String) {
        #expect(Markdown.blocks(text) == [.list(["a", "b", "c"].map { .init(marker: .bullet, blocks: [.paragraph($0)]) })])
    }

    @Test func numbersListsThatRepeatOne() {
        #expect(Markdown.blocks("1. a\n1. b") == [.list([.init(marker: .number(1), blocks: [.paragraph("a")]), .init(marker: .number(2), blocks: [.paragraph("b")])])])
        #expect(Markdown.blocks("3. a\n4. b") == [.list([.init(marker: .number(3), blocks: [.paragraph("a")]), .init(marker: .number(4), blocks: [.paragraph("b")])])])
    }

    @Test func readsTables() {
        let text = "Prices:\n| Item | Cost |\n| :-- | --: |\n| `a|b` | $5 |\n| c \\| d |\n\nEnd"
        #expect(Markdown.blocks(text) == [
            .paragraph("Prices:"),
            .table(.init(alignments: [.leading, .trailing], header: ["Item", "Cost"], rows: [["`a|b`", "$5"], ["c | d", ""]])),
            .paragraph("End"),
        ])
    }

    @Test func leavesOrdinaryTextAlone() {
        for text in ["#hashtag", "*italic* start", "-5 degrees", "a | b", "It was\n1984. Then", "**bold**"] {
            #expect(Markdown.blocks(text) == [.paragraph(text)])
        }
    }

    @Test func readsMathOnItsOwnLines() {
        #expect(Markdown.blocks("So\n\\[\nx = 1\n\\]\nthen") == [.paragraph("So"), .math("x = 1"), .paragraph("then")])
        #expect(Markdown.blocks("$$x = 1$$") == [.math("x = 1")])
        #expect(Markdown.blocks("The $$x$$ law") == [.paragraph("The $$x$$ law")])
        #expect(Markdown.blocks("\\[Your name\\]") == [.paragraph("\\[Your name\\]")])
        #expect(Markdown.blocks("- a\n  $$\n  y\n  $$") == [.list([.init(marker: .bullet, blocks: [.paragraph("a"), .math("y")])])])
    }

    /// Replies are shown as they arrive, so every beginning of one has to work.
    @Test func readsHalfWrittenReplies() {
        #expect(Markdown.blocks("```py\nprint(") == [.code(language: "py", text: "print(")])
        #expect(Markdown.blocks("| a | b |\n| --") == [.paragraph("| a | b |\n| --")])
        let text = "# T\n1. a\n   - b\n\n| a | b |\n|---|---|\n| $x$ | 2 |\n\n> q\n\n$$\n\\frac{1}{2}\n$$\n```\ncode\n```\n"
        for end in 0...text.count {
            let blocks = Markdown.blocks(String(text.prefix(end)))
            for case .math(let tex) in blocks { _ = ReadableMath.text(tex) }
        }
    }
}

struct MathTests {
    @Test(arguments: [
        ("Total: $\\sum_{i=1}^{6} d_i = 20$.", ["\\sum_{i=1}^{6} d_i = 20"]),
        ("\\(a^2\\) and \\(b_1\\)", ["a^2", "b_1"]),
        ("Let $x$, $y$ and $n$th; $E = mc^2$, $y = mx + b$", ["x", "y", "n", "E = mc^2", "y = mx + b"]),
        ("$20$ and $2xy + 3$ and $3x^2 dx$", ["20", "2xy + 3", "3x^2 dx"]),
        ("$ \\frac{1}{2} $ and **$x^2$**", ["\\frac{1}{2}", "x^2"]),
        ("المعادلة $x^2 + 1$ تكلف $5، و\\(y\\)", ["x^2 + 1", "y"]),
        ("It cost $5 million, then $x^2$, then $6 and $y$.", ["x^2", "y"]),
        ("If a ticket costs $12 and you buy $n$ tickets, you pay $12n$ dollars.", ["n", "12n"]),
        ("`$x$` \\(y\\)", ["y"]),
    ])
    func findsMath(text: String, math: [String]) {
        #expect(InlineMath.pieces(text).compactMap { if case .math(let tex) = $0 { tex } else { nil } } == math)
    }

    @Test(arguments: [
        "$5 or $10", "costs $5, not $6.50", "US$5 to US$10", "$5-$10", "5$-10$ or 5 $ - 10 $", "$1,000 and $2,000", "between $5 and 10$",
        "$5/month, 10$", "**$5**, **2$** and **Fee: $5**", "Rated $$ to $$$, others $", "The $$ place and the other $$ place", "$HOME and $PATH",
        "$HOME/bin:$PATH and $a-$b", "`$x^2$` and ``a ` $y^2$``", "\\$x^2\\$ and \\$5", "السعر $5 أو $10", "بين $5 و10$ و $٥-$١٠",
        "Dear \\[Your Name\\], see \\[1\\]", "https://x.io/?$filter=a&$top=5", "Half: $\\frac{1}{", "Half: \\(\\frac{1}{", "type `\\(x\\)",
    ])
    func leavesPricesAndCodeAlone(text: String) {
        #expect(InlineMath.pieces(text) == [.text(text)])
    }

    @Test(arguments: [
        ("\\sum_{i=1}^{6} d_i = 20", "∑ᵢ₌₁⁶ dᵢ = 20"),
        ("x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}", "x = (−b ± √(b² − 4ac))/2a"),
        ("E = mc^2", "E = mc²"),
        ("\\frac{1}{2}", "1/2"),
        ("\\left( \\frac{a}{b} \\right)^2", "(a/b)²"),
        ("\\sqrt[3]{x} \\leq \\infty", "∛x ≤ ∞"),
        ("x \\in \\mathbb{R}, \\ \\text{for all } x", "x ∈ ℝ, for all x"),
        ("\\int_0^\\infty e^{-x} \\, dx", "∫₀^∞e⁻ˣ dx"),
        ("\\begin{aligned} a &= b \\\\[4pt] c &= d \\end{aligned}", "a = b\nc = d"),
        ("50\\% \\approx \\hat{x}", "50% ≈ x\u{302}"),
        ("\\sin x + \\log_2 8", "sin x + log₂ 8"),
        ("v_{max}", "vₘₐₓ"),
        ("\\pi r^2 \\times 10^{-3}", "πr² × 10⁻³"),
        ("\\binom{n}{k}", "C(n, k)"),
        ("x \\neq y \\not= z", "x ≠ y ≠ z"),
        ("\\frac{1}{", "1/"),
    ])
    func readsWell(tex: String, text: String) {
        #expect(ReadableMath.text(tex) == text)
    }

    @Test func raisesWhatHasNoSmallCharacter() {
        #expect(ReadableMath.runs("2^{\\sqrt{2}}") == [MathRun(text: "2"), MathRun(text: "√2", level: 1)])
        #expect(ReadableMath.runs("Q_{Q}") == [MathRun(text: "Q"), MathRun(text: "Q", level: -1)])
    }
}

struct PlainTextTests {
    @Test func readsAloudWithoutSymbols() {
        let text = """
            ## Hello *there*
            Use `greet()` and **[this link](https://example.com)**, snake_case, 2 * 3.
            - \\(x^2\\)

            ---
            ```sh
            rm -rf
            ```
            | A | B |
            |---|---|
            | 1 | **2** |
            """
        #expect(PlainText.spoken(text, codeBlock: "Code block.") == """
            Hello there
            Use greet() and this link, snake_case, 2  3.
            x²
            Code block.
            A, B
            1, 2
            """)
    }

    @Test(arguments: [("مرحبا iPhone", true), ("Hello مرحبا there", false), ("123", false), ("", false), ("**كود**: `let a = 1`", true), ("ما الفرق بين TCP وUDP؟", true)])
    func knowsWhichWayTextRuns(text: String, isRightToLeft: Bool) {
        #expect(PlainText.isRightToLeft(text) == isRightToLeft)
    }
}
