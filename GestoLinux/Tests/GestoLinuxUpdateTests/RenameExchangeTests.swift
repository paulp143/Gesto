#if os(Linux)
import Foundation
import GestoCore
import Testing
@testable import GestoLinuxUpdate

@Suite("RenameExchange")
struct RenameExchangeTests {
    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-exchange-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func makeFolder(_ name: String, marker: String, in root: URL) throws -> URL {
        let folder = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try marker.write(to: folder.appendingPathComponent("marker"), atomically: true, encoding: .utf8)
        return folder
    }

    private func marker(of folder: URL) throws -> String {
        try String(contentsOf: folder.appendingPathComponent("marker"), encoding: .utf8)
    }

    @Test("two directories swap their contents in one step")
    func exchangeSwapsTwoDirectories() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let old = try makeFolder("old", marker: "old", in: root)
        let new = try makeFolder("new", marker: "new", in: root)
        try RenameExchange.exchange(old.path, new.path)
        #expect(try marker(of: old) == "new")
        #expect(try marker(of: new) == "old")
    }

    @Test("a missing side fails and changes nothing")
    func exchangeWithAMissingSideChangesNothing() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let old = try makeFolder("old", marker: "old", in: root)
        let missing = root.appendingPathComponent("missing")
        #expect(throws: UpdateInstallFailure.installFailed) {
            try RenameExchange.exchange(old.path, missing.path)
        }
        #expect(try marker(of: old) == "old")
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }
}
#endif
