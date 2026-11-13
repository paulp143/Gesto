import Foundation
import GestoCore
import os

/// Reads the profiles shipped in the app bundle (`Contents/Resources/Profiles/*.json`).
/// Runs once at launch.
struct BundleProfileStorage: ProfileStorage {
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "profile")

    /// `nil` if the bundle has no Profiles folder.
    let directory: URL?

    init(bundle: Bundle = .main) {
        self.init(directory: bundle.url(forResource: "Profiles", withExtension: nil))
    }

    init(directory: URL?) {
        self.directory = directory
    }

    func loadProfileFiles() -> [ProfileFile] {
        guard let directory else { return [] }
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
        } catch CocoaError.fileReadNoSuchFile {
            return []
        } catch {
            Self.logger.error("Could not list profiles: \(error.localizedDescription, privacy: .public)")
            return []
        }
        return urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map { ProfileFile(name: $0.lastPathComponent, data: try? Data(contentsOf: $0)) }
    }
}
