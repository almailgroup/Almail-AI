import Foundation
import Testing
@testable import AlmailAI

struct TypingTests {
    /// What shows once everything up to a mark is typed.
    private func typed(_ text: String, upTo mark: String) -> String {
        let count = text.count - (text.components(separatedBy: mark).dropFirst().joined(separator: mark).count)
        return Typing.visible(text, count: count)
    }

    @Test func typesPlainWordsLetterByLetter() {
        let text = "Kuwait City is the capital."
        #expect((0...text.count).map { Typing.visible(text, count: $0) } == (0...text.count).map { String(text.prefix($0)) })
        #expect(Typing.visible(text, count: 99) == text)
        #expect(Typing.visible("مرحبا بك", count: 5) == "مرحبا")
    }

    @Test func closesWhatIsHalfTyped() {
        #expect(typed("Use **bold words** here", upTo: "bold w") == "Use **bold w**")
        #expect(typed("Use **bold words** here", upTo: "bold ") == "Use **bold**")
        #expect(typed("Use **bold** here", upTo: "**") == "Use ")
        #expect(typed("Use **bold** here", upTo: "*") == "Use ")
        #expect(typed("Use *soft* and `let a = 1` too", upTo: "so") == "Use *so*")
        #expect(typed("Use *soft* and `let a = 1` too", upTo: "let") == "Use *soft* and `let`")
        #expect(typed("**One *two* three** four", upTo: "tw") == "**One *tw***")
        #expect(typed("Read [the guide](https://a.b/c) now", upTo: "the g") == "Read the g")
        #expect(typed("Read [the guide](https://a.b/c) now", upTo: "https") == "Read the guide")
        #expect(typed("Read [the guide](https://a.b/c) now", upTo: ") n") == "Read [the guide](https://a.b/c) n")
    }

    @Test func leavesOrdinarySymbolsAlone() {
        #expect(typed("2 * 3 and 4*5 are products", upTo: "are") == "2 * 3 and 4*5 are")
        #expect(typed("It costs $5 or $10 today", upTo: "to") == "It costs $5 or $10 to")
        #expect(typed("Use snake_case_names often", upTo: "case") == "Use snake_case")
        #expect(typed("See [1] and [2] below", upTo: "be") == "See [1] and [2] be")
    }

    @Test func showsMathAllAtOnce() {
        #expect(typed("So $x^2 + 1$ is", upTo: "x^2") == "So ")
        #expect(typed("So $x^2 + 1$ is", upTo: "1$") == "So $x^2 + 1$")
        #expect(typed("So \\(a + b\\) is", upTo: "a +") == "So ")
        #expect(typed("Then:\n\\[ a + b \\]\nEnd", upTo: "a +") == "Then:\n")
        #expect(typed("Then:\n$$\na + b\n$$\nEnd", upTo: "a +") == "Then:\n")
        #expect(typed("Then:\n$$\na + b\n$$\nEnd", upTo: "E") == "Then:\n$$\na + b\n$$\nE")
    }

    @Test func waitsForBlocksToMakeSense() {
        #expect(typed("Hi\n## Plan", upTo: "##") == "Hi\n")
        #expect(typed("Hi\n## Plan", upTo: "P") == "Hi\n## P")
        #expect(typed("- One\n- Two", upTo: "\n-") == "- One\n")
        #expect(typed("1. One\n2. Two", upTo: "\n2") == "1. One\n")
        let table = "Prices:\n\n| A | B |\n| - | - |\n| 1 | 2 |"
        #expect(typed(table, upTo: "| A") == "Prices:\n\n")
        #expect(typed(table, upTo: "| - |") == "Prices:\n\n")
        #expect(typed(table, upTo: "| 1") == "Prices:\n\n| A | B |\n| - | - |\n| 1")
        let code = "Run:\n```swift\nlet a = \"**\"\n```\nDone"
        #expect(typed(code, upTo: "```sw") == "Run:\n")
        #expect(typed(code, upTo: "\"*") == "Run:\n```swift\nlet a = \"*")
        #expect(typed(code, upTo: "\n``") == "Run:\n")
        #expect(typed(code, upTo: "\"\n`") == "Run:\n```swift\nlet a = \"**\"\n")
    }

    @Test func expectsTheRestOfWhatHasNotArrived() {
        func arrived(_ text: String) -> String { Typing.visible(text, count: text.count) }
        #expect(arrived("Read [the guide](https://a") == "Read the guide")
        #expect(arrived("Read [the gui") == "Read the gui")
        #expect(arrived("So $x^2 +") == "So ")
        #expect(arrived("It costs $5 or") == "It costs $5 or")
        #expect(arrived("Use *so") == "Use *so*")
        #expect(arrived("4*5 is") == "4*5 is")
        #expect(arrived("Run `ls") == "Run `ls`")
        #expect(arrived("Then:\n$$a + b") == "Then:\n")
        #expect(arrived("An open [bracket\nEnd") == "An open [bracket\nEnd")
    }

    /// Letters only ever get added: nothing that was read changes or disappears.
    @Test func neverTakesWordsBack() {
        let text = """
            ## Pour-over **coffee**
            Use **15 g of *good* coffee** to `250 ml`, a ratio of $1:16$, or [more](https://example.com).

            1. Heat the ***water*** to 94 °C.
            2. Rinse, then:
               - 50 ml, *slowly*
               - ~~100 ml~~ the rest

            | Grind | Time |
            | :-- | --: |
            | Fine | **2:30** |

            ```swift
            print("Pour \\(water) ml") // **
            ```

            \\[ t = \\frac{V}{r} \\]

            It costs $5 or $10. **القهوة** جاهزة.
            """
        var before = ""
        // It arrives in pieces of 40 letters, and is all typed before the next one comes.
        for count in 0...text.count {
            let arrived = String(text.prefix((count / 40 + 1) * 40))
            let now = PlainText.spoken(Typing.visible(arrived, count: count), codeBlock: "code")
            #expect(now.hasPrefix(before.trimmingCharacters(in: .whitespacesAndNewlines.union([","]))), "At \(count): “\(before)” became “\(now)”")
            for symbol in ["*", "`", "\\", "~", "](", "| ", "$1:", "#"] { #expect(!now.contains(symbol), "At \(count): \(now)") }
            before = now
        }
        #expect(Typing.visible(text, count: text.count) == text)
    }

    @Test func keepsUp() {
        #expect(Typing.step(waiting: 1) == 3)
        #expect(Typing.step(waiting: 600) == 10)
        #expect(Typing.step(waiting: 100_000) == 14)
    }
}
