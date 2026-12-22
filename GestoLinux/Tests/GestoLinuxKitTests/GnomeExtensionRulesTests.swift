import Foundation
import Testing
@testable import GestoLinuxKit

/// Rules for the sources of the GNOME Shell extension (`GestoLinux/GnomeExtension`). The extension runs inside
/// the compositor, so what it may not do is checked on every Linux and macOS test run: no network, no window
/// titles, no clipboard, no file writes, no `eval`, and no timers except one-shot ones where they are needed.
@Suite("GNOME Shell extension rules")
struct GnomeExtensionRulesTests {
    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("GnomeExtension")

    /// Text that no shipped source may contain.
    private static let forbidden = [
        "Soup", "get_title", "ClipboardType.CLIPBOARD", "set_text(St.Clipboard",
        "replace_contents", "replace_async", "replace_readwrite", "append_to", "create_async", "create_readwrite",
        "open_readwrite", "file_set_contents",
        "setTimeout", "setInterval", "idle_add", "Subprocess", "spawn", "connect_to_host",
    ]

    /// The only files that may hold a timer, and only a one-shot one.
    private static let timerFiles: Set<String> = ["lib/overlay.js", "lib/selection.js", "lib/trigger.js"]

    /// Every shipped source by its path inside the extension folder; the tests are not shipped.
    private static func sources() throws -> [(path: String, text: String)] {
        var paths = ["extension.js"]
        let library = folder.appendingPathComponent("lib")
        let enumerator = try #require(FileManager.default.enumerator(atPath: library.path))
        while let entry = enumerator.nextObject() as? String {
            if entry.hasSuffix(".js") { paths.append("lib/" + entry) }
        }
        return try paths.sorted().map {
            ($0, try String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8))
        }
    }

    @Test func theSourcesAreFound() throws {
        let paths = try Self.sources().map(\.path)
        for path in ["extension.js", "lib/connection.js", "lib/reporter.js", "lib/logic/focus.js", "lib/logic/wire.js"] {
            #expect(paths.contains(path), "\(path)")
        }
    }

    @Test func nothingForbiddenIsUsed() throws {
        for source in try Self.sources() {
            for word in Self.forbidden {
                #expect(!source.text.contains(word), "\(source.path) mentions \(word)")
            }
            #expect(source.text.firstMatch(of: /\beval\s*\(|new Function\b/) == nil, "\(source.path) evaluates text")
        }
    }

    @Test func theLogicFolderNeedsNoShellAndNoLibraries() throws {
        for source in try Self.sources() where source.path.hasPrefix("lib/logic/") {
            #expect(!source.text.contains("gi://"), "\(source.path)")
            #expect(!source.text.contains("resource://"), "\(source.path)")
        }
    }

    @Test func timersAreOneShotAndOnlyWhereTheyAreAllowed() throws {
        for source in try Self.sources() where source.text.contains("timeout_add") {
            #expect(Self.timerFiles.contains(source.path), "\(source.path) has a timer")
            #expect(source.text.contains("GLib.SOURCE_REMOVE"), "\(source.path)")
            #expect(!source.text.contains("GLib.SOURCE_CONTINUE"), "\(source.path)")
        }
    }

    @Test func theMetadataNamesTheSupportedShells() throws {
        struct Metadata: Decodable {
            let uuid: String
            let shellVersion: [String]

            enum CodingKeys: String, CodingKey {
                case uuid
                case shellVersion = "shell-version"
            }
        }
        let data = try Data(contentsOf: Self.folder.appendingPathComponent("metadata.json"))
        let metadata = try JSONDecoder().decode(Metadata.self, from: data)
        #expect(metadata.uuid == "gesto@paulp143.github.io")
        #expect(Set(metadata.shellVersion.compactMap(Int.init)) == ShellHandshake.supportedShellMajors)
        #expect(metadata.shellVersion.count == ShellHandshake.supportedShellMajors.count)
    }
}
