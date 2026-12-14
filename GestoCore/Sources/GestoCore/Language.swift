/// The UI languages of Gesto (issue #262). Any other or unknown system language falls back to English.
public enum Language: String, CaseIterable, Sendable {
    case german = "de"
    case english = "en"

    /// Used when no preferred language is German or English (decision of 14.12.2026).
    public static let fallback: Language = .english

    /// The primary subtag decides: "de", "de-CH" and "de_AT.UTF-8@euro" give German, "en", "en-GB" and
    /// "en_US.UTF-8" English; every other tag, including "", gives nil. Case-insensitive.
    public init?(languageTag: String) {
        let separators: Set<Character> = ["-", "_", ".", "@"]
        let primary = languageTag.split(whereSeparator: { separators.contains($0) }).first?.lowercased()
        switch primary {
        case "de": self = .german
        case "en": self = .english
        default: return nil
        }
    }

    /// The first entry that is German or English; `fallback` if none is (macOS: `Bundle.preferredLocalizations`).
    public static func resolve(preferredLanguages: [String]) -> Language {
        for tag in preferredLanguages {
            if let language = Language(languageTag: tag) { return language }
        }
        return fallback
    }

    /// Linux, following gettext: the locale is the first non-empty value of LC_ALL, LC_MESSAGES, LANG.
    /// No locale, or "C", "POSIX" or "C.<anything>", gives `fallback` (LANGUAGE is ignored then, as gettext does).
    /// Otherwise the first entry of the colon-separated LANGUAGE that is German or English wins; if there is none,
    /// the locale's own primary subtag decides; if that is neither, `fallback`.
    public static func resolve(environment: [String: String]) -> Language {
        let locale = ["LC_ALL", "LC_MESSAGES", "LANG"].lazy.compactMap { environment[$0] }.first { !$0.isEmpty }
        guard let locale, !isCLocale(locale) else { return fallback }
        if let list = environment["LANGUAGE"], !list.isEmpty {
            for entry in list.split(separator: ":") {
                if let language = Language(languageTag: String(entry)) { return language }
            }
        }
        return Language(languageTag: locale) ?? fallback
    }

    /// True for "C", "POSIX" and "C.<anything>" (for example "C.UTF-8").
    static func isCLocale(_ value: String) -> Bool {
        value == "C" || value == "POSIX" || value.hasPrefix("C.")
    }
}
