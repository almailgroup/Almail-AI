import Foundation

/// The same Cloudflare Worker the website uses. It keeps the Gemini key.
struct WorkerAssistant: Assistant {
    static let address = URL(string: "https://almail-ai.steep-band-c624.workers.dev/")!

    /// A random number for this device, so the server can count its messages.
    let visitor: String
    var session = URLSession(configuration: .ephemeral)

    func reply(to request: ReplyRequest) -> AsyncThrowingStream<ReplyEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await send(request) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func send(_ request: ReplyRequest, onEvent: (ReplyEvent) -> Void) async throws {
        var post = URLRequest(url: Self.address)
        post.httpMethod = "POST"
        // Thinking can take a while before the first word.
        post.timeoutInterval = 150
        post.setValue("application/json", forHTTPHeaderField: "Content-Type")
        post.setValue("app://almail-ai", forHTTPHeaderField: "Origin")
        post.setValue(visitor, forHTTPHeaderField: "X-Visitor")
        post.httpBody = try JSONEncoder().encode(request)

        let (bytes, response): (URLSession.AsyncBytes, URLResponse)
        do {
            (bytes, response) = try await session.bytes(for: post)
        } catch {
            try Task.checkCancellation()
            throw ReplyFailure(.offline)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            var body = Data()
            for try await byte in bytes.prefix(4000) { body.append(byte) }
            throw ReplyFailure(status: status, body: body)
        }

        var parser = ReplyParser()
        do {
            for try await byte in bytes {
                guard let event = parser.add(byte) else { continue }
                onEvent(event)
                if event.isLast { return }
            }
        } catch {
            try Task.checkCancellation()
            throw ReplyFailure(.cut)
        }
        if let event = parser.finish() {
            onEvent(event)
            if event.isLast { return }
        }
        throw ReplyFailure(.cut)
    }
}

extension ReplyEvent {
    fileprivate var isLast: Bool {
        switch self {
        case .done, .failed: true
        default: false
        }
    }
}
