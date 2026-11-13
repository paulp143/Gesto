import Foundation
import GestoCore

/// Reads the menu files: the default layout shipped in the app bundle
/// (`Contents/Resources/Menus/default.json`) and the optional user file
/// (`~/Library/Application Support/Gesto/menu.json`). Runs once at launch. Never writes or
/// creates anything.
struct MenuFileStorage {
    static let bundledDirectoryName = "Menus"
    static let bundledFileName = "default.json"
    static let userFileName = "menu.json"

    /// `nil` if the bundle has no `Menus/default.json`.
    let bundledFileURL: URL?
    /// `nil` if the user's Application Support directory is unknown.
    let userFileURL: URL?

    init(bundle: Bundle = .main, fileManager: FileManager = .default) {
        let bundled = bundle.url(forResource: Self.bundledDirectoryName, withExtension: nil)?
            .appendingPathComponent(Self.bundledFileName)
        let user = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Gesto", isDirectory: true)
            .appendingPathComponent(Self.userFileName)
        self.init(bundledFileURL: bundled, userFileURL: user)
    }

    init(bundledFileURL: URL?, userFileURL: URL?) {
        self.bundledFileURL = bundledFileURL
        self.userFileURL = userFileURL
    }

    /// Always returns a file. `data` is `nil` if the file is missing or unreadable, which the
    /// loader reports as `.unreadableFile`.
    func loadBundledFile() -> ProfileFile {
        ProfileFile(name: Self.bundledFileName, data: bundledFileURL.flatMap { try? Data(contentsOf: $0) })
    }

    /// `nil` if the user file does not exist (the normal case). `data` is `nil` if it exists but
    /// cannot be read.
    func loadUserFile() -> ProfileFile? {
        guard let userFileURL, FileManager.default.fileExists(atPath: userFileURL.path) else { return nil }
        return ProfileFile(name: Self.userFileName, data: try? Data(contentsOf: userFileURL))
    }
}
