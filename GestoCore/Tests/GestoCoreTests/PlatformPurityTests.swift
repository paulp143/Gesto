import Foundation
import Testing

/// Issue #1: GestoCore must compile without AppKit, Cocoa or other Apple UI frameworks.
@Suite("Platform independence")
struct PlatformPurityTests {
    static let forbiddenModules: Set<String> = [
        "AppKit", "Cocoa", "SwiftUI", "UIKit", "CoreGraphics", "Carbon",
        "ApplicationServices", "IOKit", "Quartz", "QuartzCore",
    ]

    /// Returns the module imported by `line`, or `nil` if the line is no import declaration.
    ///
    /// Handles attributes (`@preconcurrency`, `@_exported`, `@_implementationOnly(...)`),
    /// access-level imports (`public import`), scoped imports (`import struct M.T`),
    /// submodules (`import M.Sub`), tabs and trailing semicolons.
    static func importedModule(in line: Substring) -> String? {
        let pattern = #/^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|package|internal|fileprivate|private)\s+)?import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?([A-Za-z_]\w*)/#
        guard let match = line.prefixMatch(of: pattern) else { return nil }
        return String(match.1)
    }

    @Test(arguments: [
        ("import AppKit", "AppKit"),
        ("  import AppKit", "AppKit"),
        ("import\tAppKit", "AppKit"),
        ("import AppKit;", "AppKit"),
        ("@preconcurrency import AppKit", "AppKit"),
        ("@_exported import AppKit", "AppKit"),
        ("@_implementationOnly import AppKit", "AppKit"),
        ("public import AppKit", "AppKit"),
        ("@preconcurrency internal import AppKit", "AppKit"),
        ("import struct AppKit.NSView", "AppKit"),
        ("import class CoreGraphics.CGContext", "CoreGraphics"),
        ("import Foundation // `tan` only.", "Foundation"),
        ("import Carbon.HIToolbox", "Carbon"),
    ] as [(String, String)])
    func parsesImportDeclarations(line: String, expected: String) {
        #expect(Self.importedModule(in: Substring(line)) == expected)
    }

    @Test(arguments: [
        "// import AppKit",
        "/// Must not import AppKit or other Apple UI frameworks.",
        "let importance = 1",
        "",
    ])
    func ignoresNonImportLines(line: String) {
        #expect(Self.importedModule(in: Substring(line)) == nil)
    }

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
                guard let module = Self.importedModule(in: line) else { continue }
                #expect(!Self.forbiddenModules.contains(module), "\(url.lastPathComponent) imports \(module)")
            }
        }
        #expect(checkedFiles >= 8)
    }
}
