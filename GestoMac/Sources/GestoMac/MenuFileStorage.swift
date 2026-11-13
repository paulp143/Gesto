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
    /// Largest menu file that is read. A real menu has a few hundred bytes; the limit only keeps
    /// a wrong file (huge or endless) from blocking the launch.
    static let maxFileSize = 256 * 1024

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
        ProfileFile(name: Self.bundledFileName, data: bundledFileURL.flatMap(Self.readRegularFile))
    }

    /// `nil` if the user file does not exist (the normal case). `data` is `nil` if it exists but
    /// cannot be read.
    func loadUserFile() -> ProfileFile? {
        guard let userFileURL, FileManager.default.fileExists(atPath: userFileURL.path) else { return nil }
        return ProfileFile(name: Self.userFileName, data: Self.readRegularFile(userFileURL))
    }

    /// The file's contents, or `nil` unless it is a regular file of at most `maxFileSize` bytes
    /// (no FIFO, device or directory; a symlink to a regular file is fine). Size is checked
    /// before reading.
    static func readRegularFile(_ url: URL) -> Data? {
        guard let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true,
              let size = values.fileSize, size <= maxFileSize else { return nil }
        return try? Data(contentsOf: url)
    }
}
