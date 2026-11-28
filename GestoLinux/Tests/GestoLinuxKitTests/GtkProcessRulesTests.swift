import Foundation
import Testing

/// Rules for the GTK processes (issue #172) and the whole Linux layer, checked by scanning the sources.
///
/// The GTK processes run the GLib main loop on the main thread, so the Dispatch main queue is never
/// drained there: `@MainActor`, `Task { }`, `DispatchQueue` or `dispatchMain` would silently never run.
/// Gesto also makes no network calls (CLAUDE.md, privacy).
@Suite("GTK process rules")
struct GtkProcessRulesTests {
    /// Executables that run a GLib main loop. Missing directories pass (they are added step by step).
    static let gtkProcessDirectories = [
        "Desktop/Sources/GestoLinuxAgent",
        "Desktop/Sources/GestoLinuxSettings",
        "Desktop/Sources/GestoHudProbe",
    ]
    static let forbiddenInGtkProcesses = ["@MainActor", "Task {", "DispatchQueue", "dispatchMain"]
    static let forbiddenNetworkAPIs = ["URLSession", "AF_INET", "getaddrinfo"]

    /// The GestoLinux package directory.
    static let packageRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    static func sourceFiles(under relativePath: String) throws -> [URL] {
        let directory = packageRoot.appendingPathComponent(relativePath)
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        return enumerator.compactMap { $0 as? URL }.filter { ["swift", "c", "h"].contains($0.pathExtension) }
    }

    @Test func gtkProcessesUseNoSwiftConcurrency() throws {
        for directory in Self.gtkProcessDirectories {
            for url in try Self.sourceFiles(under: directory) {
                let text = try String(contentsOf: url, encoding: .utf8)
                for token in Self.forbiddenInGtkProcesses {
                    #expect(!text.contains(token), "\(url.lastPathComponent) uses \(token)")
                }
            }
        }
    }

    @Test func linuxLayerMakesNoNetworkCalls() throws {
        let files = try Self.sourceFiles(under: "Sources") + Self.sourceFiles(under: "Desktop/Sources")
        #expect(!files.isEmpty)
        for url in files {
            let text = try String(contentsOf: url, encoding: .utf8)
            for token in Self.forbiddenNetworkAPIs {
                #expect(!text.contains(token), "\(url.lastPathComponent) uses \(token)")
            }
        }
    }
}
