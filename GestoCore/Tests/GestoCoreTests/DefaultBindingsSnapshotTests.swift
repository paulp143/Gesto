import Foundation
import Testing
@testable import GestoCore

/// Pins the default bindings that ship with 1.0 (issue #272): the global gestures, the quit
/// confirmation gesture, the default trigger and every bundled app profile. A change to
/// `default-bindings.snapshot` is a SemVer step, see dev-docs/public-interface.md §3.
@Suite("Default bindings snapshot (issue #272)")
struct DefaultBindingsSnapshotTests {
    private static let snapshotPath = "default-bindings.snapshot"

    /// Rendered text of all sections in the snapshot's own order.
    private static func render() throws -> [String] {
        var lines: [String] = []

        lines.append("[global]")
        lines += BindingsSnapshot.lines(for: .globalDefaults)

        lines.append("[quitConfirmation]")
        lines.append(BindingsSnapshot.gestureText(QuitConfirmation.defaultGesture))

        lines.append("[trigger]")
        lines.append(try #require(GestureTrigger.secondaryButtonDrag.presetIdentifier))

        for (platform, directory) in [("macos", "Profiles"), ("linux", "GestoLinux/Resources/profiles")] {
            let files = try CompatibilityFixtureFiles.repositoryProfileFiles(in: directory)
            let result = ProfileCatalog.load(files, global: .globalDefaults)
            #expect(result.errors.isEmpty)
            for profile in result.catalog.profiles.sorted(by: { $0.source < $1.source }) {
                lines.append("[profile \(platform) \(profile.source)]")
                lines += BindingsSnapshot.lines(for: profile)
            }
        }
        return lines
    }

    @Test("default bindings match the snapshot")
    func defaultBindingsMatchSnapshot() throws {
        let expected = CompatibilityFixtureFiles.snapshotLines(try CompatibilityFixtureFiles.text(Self.snapshotPath))
        let actual = try Self.render()
        #expect(actual == expected, Comment(rawValue: "\n" + actual.joined(separator: "\n")))
    }

    @Test("the snapshot names every bundled profile file")
    func snapshotNamesEveryBundledProfile() throws {
        let text = try CompatibilityFixtureFiles.text(Self.snapshotPath)
        let sections = text.split(separator: "\n").filter { $0.hasPrefix("[profile ") }
        let macOS = try CompatibilityFixtureFiles.repositoryProfileFiles(in: "Profiles").count
        let linux = try CompatibilityFixtureFiles.repositoryProfileFiles(in: "GestoLinux/Resources/profiles").count
        #expect(sections.count == macOS + linux)
        #expect(sections.filter { $0.hasPrefix("[profile macos ") }.count == macOS)
        #expect(sections.filter { $0.hasPrefix("[profile linux ") }.count == linux)
    }
}
