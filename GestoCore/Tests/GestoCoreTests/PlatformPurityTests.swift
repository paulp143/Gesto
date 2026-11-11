import Foundation
import Testing

/// Issue #1: GestoCore must compile without AppKit, Cocoa or other Apple UI frameworks.
@Suite("Platform independence")
struct PlatformPurityTests {
    static let forbiddenModules: Set<String> = [
        "AppKit", "Cocoa", "SwiftUI", "UIKit", "CoreGraphics", "Carbon",
        "ApplicationServices", "IOKit", "Quartz", "QuartzCore",
    ]

    @Test func coreSourcesImportNoPlatformUIFrameworks() throws {
        let sourcesDirectory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // GestoCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // GestoCore
            .appendingPathComponent("Sources/GestoCore")
        let enumerator = try #require(FileManager.default.enumerator(at: sourcesDirectory, includingPropertiesForKeys: nil))

        var checkedFiles = 0
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            checkedFiles += 1
            let content = try String(contentsOf: url, encoding: .utf8)
            for line in content.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("import ") else { continue }
                let module = trimmed.dropFirst("import ".count)
                    .split(separator: ".").first.map(String.init) ?? ""
                #expect(!Self.forbiddenModules.contains(module), "\(url.lastPathComponent) imports \(module)")
            }
        }
        #expect(checkedFiles >= 8)
    }
}
