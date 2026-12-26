#if DEBUG
import Foundation

/// Sample answers for the tests, so they never use up real messages.
/// Only part of test builds, and only when asked for.
struct StandInAssistant: Assistant {
    func reply(to request: ReplyRequest) -> AsyncThrowingStream<ReplyEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let question = request.messages.last { $0.role == .user }?.text ?? ""
                do {
                    if question.contains("offline") { throw ReplyFailure(.offline) }
                    if question.contains("limit") { throw ReplyFailure(.limit, retryAt: .now.addingTimeInterval(45)) }
                    continuation.yield(.start(left: question.contains("few") ? 3 : 50))
                    if request.think {
                        continuation.yield(.status(.thinking))
                        try await Task.sleep(for: .seconds(6))
                    }
                    if question.contains("Look up") {
                        continuation.yield(.status(.searching))
                        try await Task.sleep(for: .seconds(3))
                    }
                    let isSlow = question.contains("slowly")
                    for word in Self.answer(to: question).split(separator: " ", omittingEmptySubsequences: false) {
                        try await Task.sleep(for: .milliseconds(isSlow ? 300 : 8))
                        continuation.yield(.text(word + " "))
                    }
                    if question.contains("cut") { throw ReplyFailure(.cut) }
                    continuation.yield(.done)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func answer(to question: String) -> String {
        if question == ReplyRequest.carryOn { return "and this is the rest of it." }
        if question.contains("slowly") { return String(repeating: "One word at a time. ", count: 40) }
        if question.contains("cut") { return "This is the first half," }
        if PlainText.isRightToLeft(question) {
            return """
                ## القهوة المقطرة
                تحتاج إلى **15 غرامًا** من البن و 250 مل من الماء، أي بنسبة $1:16$ تقريبًا.

                1. سخّن الماء إلى 94°.
                2. بلّل المرشّح ثم أضف البن.
                3. صب الماء ببطء على ثلاث مراحل.

                | الطحن | الوقت |
                | :-- | --: |
                | ناعم | 2:30 |
                | متوسط | 3:00 |
                """
        }
        return """
            ## Pour-over coffee
            Use **15 g of coffee** to 250 ml of water, a ratio of about $1:16$.

            1. Heat the water to 94 °C.
            2. Rinse the filter, then add the coffee.
            3. Pour slowly, in three stages:
               - 50 ml, then wait 30 seconds
               - 100 ml, in circles
               - the rest

            | Grind | Time | Taste |
            | :-- | --: | :-- |
            | Fine | 2:30 | Strong |
            | Medium | 3:00 | Balanced |

            ```swift
            let water = coffee * 16
            print("Pour \\(water) ml")
            ```

            \\[ t = \\frac{V}{r} + \\sum_{i=1}^{3} w_i \\]

            That's it. Enjoy your [coffee](https://example.com)!
            """
    }
}
#endif
