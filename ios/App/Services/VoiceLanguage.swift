import Foundation

enum VoiceLanguage {
    /// English, Arabic, and any other language the person uses on this device.
    static var choices: [String] {
        let own = Locale.preferredLanguages.compactMap { Locale(identifier: $0).language.languageCode?.identifier }
        return (["en", "ar"] + own).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    /// A language's name in that language.
    static func name(_ language: String) -> String {
        let locale = Locale(identifier: language)
        return locale.localizedString(forLanguageCode: language)?.capitalized(with: locale) ?? language
    }

    /// The person's own regional form if they have one, such as "en-GB".
    static func locale(for language: String?) -> Locale {
        let language = language ?? Locale.current.language.languageCode?.identifier ?? "en"
        let own = Locale.preferredLanguages.map(Locale.init(identifier:)).first {
            $0.language.languageCode?.identifier == language && $0.region != nil
        }
        return own ?? Locale(identifier: ["en": "en-US", "ar": "ar-SA"][language] ?? language)
    }
}
