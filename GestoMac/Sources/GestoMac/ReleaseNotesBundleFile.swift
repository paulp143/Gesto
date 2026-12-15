import Foundation
import GestoCore
import os

/// Reads the release notes bundled into the app (issues #242, #266): `ReleaseNotes.md` in German and
/// `ReleaseNotes.en.md` in English. Read only when needed, never kept in memory.
enum ReleaseNotesBundleFile {
    private static let logger = Logger(subsystem: "com.gesto.app", category: "releaseNotes")

    /// The bundled file of `language`; `nil` if the bundle lacks it.
    static func bundledURL(for language: Language) -> URL? {
        switch language {
        case .german: Bundle.main.url(forResource: "ReleaseNotes", withExtension: "md")
        case .english: Bundle.main.url(forResource: "ReleaseNotes.en", withExtension: "md")
        }
    }

    /// `nil` if `url` is nil or the file cannot be read. The file is read in `language`. Every parse problem is
    /// logged; the valid sections are returned.
    static func load(from url: URL?, language: Language) -> ReleaseNotes? {
        let name = ReleaseNotesLocalization.fileName(for: language)
        guard let url else {
            logger.error("release notes file \(name, privacy: .public) is missing from the app bundle")
            return nil
        }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            logger.error("release notes file \(name, privacy: .public) cannot be read")
            return nil
        }
        let result = ReleaseNotesParser.parse(text, language: language)
        for issue in result.issues {
            logger.error("release notes problem in \(name, privacy: .public): \(issue.description, privacy: .public)")
        }
        return result.notes
    }

    /// The notes in `language`, else those of the other language (the English file may be missing or empty).
    static func load(
        language: Language = Localization.language,
        url: (Language) -> URL? = { bundledURL(for: $0) }
    ) -> ReleaseNotes? {
        ReleaseNotesLocalization.choose(preferred: language) { load(from: url($0), language: $0) }
    }
}
