import FoundationModels

/// Names a chat with the model built into the iPhone. Nothing leaves the device.
enum ChatNamer {
    static func name(for messages: [Message]) async -> String? {
        let model = SystemLanguageModel.default
        guard case .available = model.availability, let question = messages.first?.text, !question.isEmpty else { return nil }
        let session = LanguageModelSession(instructions: """
            Write a title for a conversation. Use two to five words, in the language of the message. \
            Answer with the title alone: no quotes and no full stop.
            """)
        guard let answer = try? await session.respond(to: "The first message:\n\(question.prefix(800))").content else { return nil }
        let title = answer.split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespaces.union(.init(charactersIn: "\"“”.«»*#"))) ?? ""
        return title.isEmpty || title.count > 60 ? nil : title
    }
}
