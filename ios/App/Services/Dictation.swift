import AVFoundation
import Speech

/// Voice typing. Uses Apple's newest on-device transcriber where it knows the
/// language, then the one behind the keyboard's microphone, then the older
/// speech recognizer, which knows the most languages.
@MainActor @Observable
final class Dictation {
    enum State {
        case idle, preparing, listening
    }

    private(set) var state = State.idle
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var microphone: Microphone?

    /// Reports everything heard so far each time it changes.
    func start(in locale: Locale, onText: @escaping (String) -> Void, onProblem: @escaping (String) -> Void) {
        guard state == .idle else { return }
        state = .preparing
        task = Task {
            do {
                guard await AVAudioApplication.requestRecordPermission() else { throw Problem.notAllowed }
                let microphone = try Microphone()
                self.microphone = microphone
                if let transcriber = await Transcriber.best(for: locale) {
                    try await transcriber.run(microphone, onReady: { self.state = .listening }, onText: onText)
                } else {
                    try await recognize(microphone, in: locale, onText: onText)
                }
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled { onProblem((error as? Problem ?? .failed).text) }
            }
            // A newer session may already have begun.
            if !Task.isCancelled { end() }
        }
    }

    /// Ends, and still delivers the last few words.
    func stop() {
        guard state != .idle else { return }
        if state == .listening { microphone?.stop() } else { cancel() }
    }

    /// Ends at once, and drops anything that would arrive late.
    func cancel() {
        guard state != .idle else { return }
        task?.cancel()
        end()
    }

    private func end() {
        microphone?.stop()
        microphone = nil
        task = nil
        state = .idle
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    enum Problem: Error {
        case notAllowed, unsupported, failed

        var text: String {
            switch self {
            case .notAllowed: String(localized: "Allow microphone access in Settings to use voice typing.")
            case .unsupported: String(localized: "Voice typing isn't available in that language.")
            case .failed: String(localized: "Voice typing stopped working. Try again.")
            }
        }
    }

    // MARK: The older recognizer

    private func recognize(_ microphone: Microphone, in locale: Locale, onText: @escaping (String) -> Void) async throws {
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else { throw Problem.unsupported }
        guard await Self.isRecognitionAllowed() else { throw Problem.notAllowed }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        let results = Self.results(of: request, from: recognizer)
        let feed = Task.detached { [sound = microphone.sound, request = Unchecked(request)] in
            for await buffer in sound { request.value.append(buffer.value) }
            request.value.endAudio()
        }
        defer { feed.cancel() }
        try microphone.start()
        state = .listening
        for try await text in results { onText(text) }
    }

    /// Called back on another thread, so it can't belong to the main one.
    private nonisolated static func isRecognitionAllowed() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
    }

    private nonisolated static func results(of request: SFSpeechRecognitionRequest, from recognizer: SFSpeechRecognizer) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let task = recognizer.recognitionTask(with: request) { result, error in
                if let result { continuation.yield(result.bestTranscription.formattedString) }
                if result?.isFinal == true || error != nil { continuation.finish() }
            }
            let running = Unchecked(task)
            continuation.onTermination = { _ in running.value.cancel() }
        }
    }
}

/// For Apple's audio types that are handed over whole, and never shared.
struct Unchecked<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

/// Sound from the microphone, as a sequence of buffers.
final class Microphone {
    let sound: AsyncStream<Unchecked<AVAudioPCMBuffer>>
    let format: AVAudioFormat
    private let engine = AVAudioEngine()
    private let continuation: AsyncStream<Unchecked<AVAudioPCMBuffer>>.Continuation

    init() throws {
        try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: .duckOthers)
        // Otherwise nothing can be felt while the microphone is on.
        try? AVAudioSession.sharedInstance().setAllowHapticsAndSystemSoundsDuringRecording(true)
        try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
        format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Dictation.Problem.failed }
        (sound, continuation) = AsyncStream.makeStream()
    }

    func start() throws {
        Self.listen(to: engine.inputNode, format: format, continuation)
        engine.prepare()
        try engine.start()
    }

    /// Apart from the class, because the block runs on the audio thread.
    private nonisolated static func listen(to node: AVAudioNode, format: AVAudioFormat, _ continuation: AsyncStream<Unchecked<AVAudioPCMBuffer>>.Continuation) {
        node.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in continuation.yield(Unchecked(buffer)) }
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation.finish()
    }
}

/// Apple's SpeechAnalyzer with whichever transcriber knows the language.
@MainActor
struct Transcriber {
    private enum Module {
        case speech(SpeechTranscriber)
        case dictation(DictationTranscriber)

        var module: any SpeechModule {
            switch self {
            case .speech(let transcriber): transcriber
            case .dictation(let transcriber): transcriber
            }
        }
    }

    private let module: Module

    static func best(for locale: Locale) async -> Transcriber? {
        if SpeechTranscriber.isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
            return Transcriber(module: .speech(SpeechTranscriber(locale: locale, preset: .progressiveTranscription)))
        }
        if let locale = await DictationTranscriber.supportedLocale(equivalentTo: locale) {
            return Transcriber(module: .dictation(DictationTranscriber(locale: locale, preset: .progressiveLongDictation)))
        }
        return nil
    }

    func run(_ microphone: Microphone, onReady: () -> Void, onText: @escaping (String) -> Void) async throws {
        // The first time, the language has to be downloaded.
        if let download = try await AssetInventory.assetInstallationRequest(supporting: [module.module]) {
            try await download.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module.module]) else { throw Dictation.Problem.unsupported }
        let analyzer = SpeechAnalyzer(modules: [module.module])
        let (input, builder) = AsyncStream.makeStream(of: AnalyzerInput.self)
        let feed = Task.detached { [sound = microphone.sound, from = microphone.format] in
            let converter = AVAudioConverter(from: from, to: format)
            for await buffer in sound {
                if let converted = buffer.value.converted(by: converter, to: format) { builder.yield(AnalyzerInput(buffer: converted)) }
            }
            builder.finish()
            try? await analyzer.finalizeAndFinishThroughEndOfInput()
        }
        defer { feed.cancel() }
        try await analyzer.start(inputSequence: input)
        try Task.checkCancellation()
        try microphone.start()
        onReady()

        switch module {
        case .speech(let transcriber): try await report(transcriber.results, to: onText)
        case .dictation(let transcriber): try await report(transcriber.results, to: onText)
        }
    }

    /// Tentative words are replaced as the transcriber makes up its mind.
    private func report<Results: AsyncSequence>(_ results: Results, to onText: (String) -> Void) async throws where Results.Element: Phrase {
        var settled = ""
        for try await result in results {
            let words = String(result.text.characters)
            if result.isFinal { settled += words }
            onText((settled + (result.isFinal ? "" : words)).trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

private protocol Phrase {
    var text: AttributedString { get }
    var isFinal: Bool { get }
}

extension SpeechTranscriber.Result: Phrase {}
extension DictationTranscriber.Result: Phrase {}

extension AVAudioPCMBuffer {
    /// The same sound in the format the transcriber wants.
    fileprivate func converted(by converter: AVAudioConverter?, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard self.format != format else { return self }
        let frames = AVAudioFrameCount((Double(frameLength) * format.sampleRate / self.format.sampleRate).rounded(.up)) + 32
        guard let converter, let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        nonisolated(unsafe) var isUsed = false
        let source = Unchecked(self)
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            status.pointee = isUsed ? .noDataNow : .haveData
            defer { isUsed = true }
            return isUsed ? nil : source.value
        }
        return error == nil && output.frameLength > 0 ? output : nil
    }
}
