import Foundation // JSONDecoder; available on Linux via swift-corelibs-foundation.

/// The UI language the user chose in Gesto's settings (decision of 14.12.2026). Stored in `GestoSettings` under
/// "language" as "system", "de" or "en"; a missing or invalid value is `.system`. Takes effect at the next start.
public enum LanguagePreference: String, CaseIterable, Codable, Sendable {
    case system
    case german = "de"
    case english = "en"

    /// `.system` asks `systemLanguage` (only then); the others are fixed.
    public func resolve(systemLanguage: () -> Language) -> Language {
        switch self {
        case .system: systemLanguage()
        case .german: .german
        case .english: .english
        }
    }

    /// Reads only the "language" field of stored settings data, so a process start does not decode all settings.
    /// nil data, invalid JSON, a missing key or an unknown value give `.system`.
    public static func stored(inSettingsData data: Data?) -> LanguagePreference {
        guard let data,
              let probe = try? JSONDecoder().decode(Probe.self, from: data),
              let raw = probe.language,
              let value = LanguagePreference(rawValue: raw) else { return .system }
        return value
    }

    private struct Probe: Decodable {
        let language: String?
    }
}
