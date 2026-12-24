import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Whatever answers. The app talks to the Worker, and tests to a stand-in.
protocol Assistant: Sendable {
    /// Ends after `done` or `failed`. Throws a ReplyFailure if it can't be reached.
    func reply(to request: ReplyRequest) -> AsyncThrowingStream<ReplyEvent, any Error>
}
