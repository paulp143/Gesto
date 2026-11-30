import Foundation
import Testing

/// GestoLinuxKit is the pure, macOS-testable part of the Linux layer. It may import GestoCore and the
/// import-free GestoAgentProtocol only: no Foundation, Glibc or Darwin, so every line of it also runs in
/// `swift test` on a Mac.
@Suite("GestoLinuxKit purity")
struct KitPurityTests {
    static let allowedModules: Set<String> = ["GestoCore", "GestoAgentProtocol"]

    // Copied from PlatformPurityTests: test helpers cannot be shared across packages.
    static func importedModule(in line: Substring) -> String? {
        let pattern = #/^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|package|internal|fileprivate|private)\s+)?import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?([A-Za-z_]\w*)/#
        guard let match = line.prefixMatch(of: pattern) else { return nil }
        return String(match.1)
    }

    @Test(arguments: [
        ("@preconcurrency import Glibc", "Glibc"),
        ("import struct Foundation.Date", "Foundation"),
        ("public import Darwin", "Darwin"),
    ])
    func regexFindsScopedAndAttributedImports(line: String, module: String) {
        #expect(Self.importedModule(in: Substring(line)) == module)
    }

    @Test func kitImportsOnlyGestoCoreAndTheAgentProtocol() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/GestoLinuxKit")
        let enumerator = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var checked = 0
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            checked += 1
            let text = try String(contentsOf: url, encoding: .utf8)
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                if let module = Self.importedModule(in: line) {
                    #expect(Self.allowedModules.contains(module), "\(url.lastPathComponent) imports \(module)")
                }
            }
        }
        #expect(checked > 0)
    }
}
