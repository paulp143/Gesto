#if os(Linux)
import Foundation
import Glibc
import Testing
@testable import GestoLinuxSystem

/// Checks the parser against the kernel's real record layout.
@Suite("InotifyWatcher")
struct InotifyWatcherTests {
    @Test func reportsCreatedEventNode() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-inotify-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let watcher = try #require(InotifyWatcher(directory: directory.path))
        // Created with open(2) like devtmpfs creates device nodes. Foundation's `createFile` writes a
        // temporary file and renames it, which produces IN_MOVED_TO instead of IN_CREATE.
        let descriptor = Glibc.open(directory.appendingPathComponent("event99").path, O_CREAT | O_WRONLY, 0o600)
        try #require(descriptor >= 0)
        _ = Glibc.close(descriptor)

        let events = watcher.readEvents()
        let created = events.first { $0.name == "event99" }
        #expect(created != nil)
        #expect((created?.mask ?? 0) & UInt32(IN_CREATE) != 0)
    }

    @Test func reportsMaskedEventsOnly() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-inotify-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("existing").path
        let descriptor = Glibc.open(file, O_CREAT | O_WRONLY, 0o600)
        try #require(descriptor >= 0)
        _ = Glibc.close(descriptor)

        let watcher = try #require(InotifyWatcher(directory: directory.path, mask: UInt32(IN_CREATE)))
        _ = chmod(file, 0o644)
        #expect(!waitReadable(watcher.fd, timeoutMilliseconds: 200))
        let created = Glibc.open(directory.appendingPathComponent("new").path, O_CREAT | O_WRONLY, 0o600)
        _ = Glibc.close(created)
        #expect(waitReadable(watcher.fd))
        #expect(watcher.readEvents().map(\.name) == ["new"])
    }

    @Test func addWatchCoversSecondDirectory() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-inotify-\(UUID().uuidString)")
        let first = base.appendingPathComponent("first")
        let second = base.appendingPathComponent("second")
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }

        let watcher = try #require(InotifyWatcher(directory: first.path, mask: UInt32(IN_CREATE)))
        #expect(watcher.addWatch(second.path, mask: UInt32(IN_CREATE)))
        let descriptor = Glibc.open(second.appendingPathComponent("event7").path, O_CREAT | O_WRONLY, 0o600)
        _ = Glibc.close(descriptor)
        #expect(waitReadable(watcher.fd))
        #expect(watcher.readEvents().map(\.name) == ["event7"])
    }

    @Test func missingDirectoryGivesNoWatcher() {
        #expect(InotifyWatcher(directory: "/nonexistent-gesto-directory") == nil)
    }
}
#endif
