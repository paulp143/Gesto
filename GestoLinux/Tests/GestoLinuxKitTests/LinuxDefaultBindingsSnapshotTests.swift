import Foundation
import GestoCore
import Testing
@testable import GestoLinuxKit

/// Pins the effective global bindings on Linux (issue #272): `LinuxActionMap.defaults` is
/// `ActionMap.globalDefaults` without the gestures that have no Linux equivalent. A change to
/// the snapshot is a SemVer step, see dev-docs/public-interface.md §3.
@Suite("Linux default bindings snapshot (issue #272)")
struct LinuxDefaultBindingsSnapshotTests {
    private static let snapshot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/linux-global-defaults.snapshot")

    @Test("effective Linux global bindings match the snapshot")
    func linuxGlobalDefaultsMatchSnapshot() throws {
        let text = String(decoding: try Data(contentsOf: Self.snapshot), as: UTF8.self)
        var expected = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { !$0.hasPrefix("#") }
        while expected.last == "" {
            expected.removeLast()
        }
        let actual = BindingsSnapshot.lines(for: LinuxActionMap.defaults)
        #expect(actual == expected, Comment(rawValue: "\n" + actual.joined(separator: "\n")))
    }
}
