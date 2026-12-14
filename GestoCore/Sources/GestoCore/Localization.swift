#if canImport(os)
import os
#else
import Synchronization
#endif

/// The UI language of this process (issue #262). Each entry point calls `configure` once, before the first text is
/// read. Until then the language is German: tests never configure, so the existing German expectations hold on any
/// system; English tests bind `override`.
public enum Localization {
    /// Tests only: `Localization.$override.withValue(.english) { … }`. Safe with parallel tests.
    @TaskLocal public static var override: Language?

    private static let configured = ConfiguredLanguage()

    /// `override` if bound, else the configured language (German before `configure`).
    public static var language: Language {
        override ?? configured.get()
    }

    /// Sets the process language. Called once by each entry point; tests never call it with `.english`.
    public static func configure(_ language: Language) {
        configured.set(language)
    }

    /// The text for the current `language`.
    public static func text(de german: String, en english: String) -> String {
        text(de: german, en: english, in: language)
    }

    /// The text for `language`.
    public static func text(de german: String, en english: String, in language: Language) -> String {
        switch language {
        case .german: german
        case .english: english
        }
    }
}

/// The configured language behind a lock, because a Sendable global may not hold a plain `var`.
/// German until `Localization.configure` runs.
final class ConfiguredLanguage: Sendable {
#if canImport(os)
    private let storage = OSAllocatedUnfairLock<Language>(initialState: .german)
    func get() -> Language { storage.withLock { $0 } }
    func set(_ language: Language) { storage.withLock { $0 = language } }
#else
    private let storage = Mutex<Language>(.german)
    func get() -> Language { storage.withLock { $0 } }
    func set(_ language: Language) { storage.withLock { $0 = language } }
#endif
}
