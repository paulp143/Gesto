import Foundation
import Testing

/// The daemon has no network code (issue #207): only the update helper talks to the network, and the
/// daemon neither links nor imports it. This reads the sources of the daemon-side targets and fails on
/// any use of the network libraries. The matching package rule is that `GestoLinuxDaemon` does not depend
/// on `GestoLinuxUpdate`, see `Package.swift`.
@Suite("Network-free daemon")
struct NetworkFreeDaemonTests {
    static let targets = ["GestoLinuxDaemon", "GestoLinuxSystem", "GestoLinuxKit"]
    static let forbidden = ["FoundationNetworking", "URLSession", "URLRequest", "GestoLinuxUpdate"]

    @Test func daemonSourcesUseNoNetworkCode() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources")
        var checked = 0
        for target in Self.targets {
            let enumerator = try #require(
                FileManager.default.enumerator(at: sources.appendingPathComponent(target), includingPropertiesForKeys: nil)
            )
            for case let url as URL in enumerator where url.pathExtension == "swift" {
                checked += 1
                let text = try String(contentsOf: url, encoding: .utf8)
                for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                    for word in Self.forbidden {
                        #expect(!line.contains(word), "\(target)/\(url.lastPathComponent) mentions \(word)")
                    }
                }
            }
        }
        #expect(checked > 0)
    }

    @Test func thePackageGivesTheDaemonNoUpdateDependency() throws {
        let manifest = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Package.swift")
        let text = try String(contentsOf: manifest, encoding: .utf8)
        let daemonLines = text.split(separator: "\n").filter { $0.contains("name: \"GestoLinuxDaemon\"") }
        #expect(daemonLines.count == 1)
        #expect(daemonLines.allSatisfy { !$0.contains("GestoLinuxUpdate") })
    }
}
