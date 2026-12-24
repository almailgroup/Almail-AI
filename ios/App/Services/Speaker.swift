import AVFoundation

/// Reads replies aloud, with the voices on the device.
@MainActor @Observable
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var speakingID: String?
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Starts, or stops if it was already reading this. False if there's no voice for the language.
    func toggle(_ message: Message) -> Bool {
        let wasSpeaking = speakingID == message.id
        stop()
        guard !wasSpeaking else { return true }
        let text = PlainText.spoken(message.text, codeBlock: String(localized: "Code block."))
        let voiceLocale = VoiceLanguage.locale(for: PlainText.isRightToLeft(text) ? "ar" : otherLanguage)
        guard let voice = Self.voice(for: voiceLocale) else { return false }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        speakingID = message.id
        synthesizer.speak(utterance)
        return true
    }

    func stop() {
        guard speakingID != nil else { return }
        speakingID = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    /// Latin letters are read in the person's own language, unless that's Arabic.
    private var otherLanguage: String {
        let own = Locale.current.language.languageCode?.identifier ?? "en"
        return own == "ar" ? "en" : own
    }

    private static func voice(for locale: Locale) -> AVSpeechSynthesisVoice? {
        let language = locale.language.languageCode?.identifier ?? "en"
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(language) }
        // The best quality first, then the person's own region.
        return voices.max { a, b in
            let region = locale.identifier(.bcp47)
            return (a.quality.rawValue, a.language == region ? 1 : 0) < (b.quality.rawValue, b.language == region ? 1 : 0)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { finish() }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { finish() }

    /// Lets other sound play normally again, unless another reply is being read by now.
    private nonisolated func finish() {
        Task { @MainActor in
            guard !synthesizer.isSpeaking else { return }
            speakingID = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
