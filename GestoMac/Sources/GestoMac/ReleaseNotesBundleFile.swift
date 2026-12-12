import Foundation
import GestoCore
import os

/// Reads the `ReleaseNotes.md` bundled into the app (issue #242). Read only when needed, never kept in memory.
enum ReleaseNotesBundleFile {
    private static let logger = Logger(subsystem: "com.gesto.app", category: "releaseNotes")

    static var bundledURL: URL? {
        Bundle.main.url(forResource: "ReleaseNotes", withExtension: "md")
    }

    /// `nil` if `url` is nil or the file cannot be read. Every parse problem is logged; the valid sections are returned.
    static func load(from url: URL?) -> ReleaseNotes? {
        guard let url else {
            logger.error("release notes file is missing from the app bundle")
            return nil
        }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            logger.error("release notes file cannot be read")
            return nil
        }
        let result = ReleaseNotesParser.parse(text)
        for issue in result.issues {
            logger.error("release notes problem: \(issue.description, privacy: .public)")
        }
        return result.notes
    }
}
