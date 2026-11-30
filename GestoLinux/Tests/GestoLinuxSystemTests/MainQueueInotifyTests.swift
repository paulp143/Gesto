#if os(Linux)
import Foundation
import Glibc
import Testing
import GestoLinuxKit
@testable import GestoLinuxSystem

@MainActor
@Suite("MainQueueInotify")
struct MainQueueInotifyTests {
    @Test func firesOnRenameInTempDirectory() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-mqi-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        var received: [String] = []
        let inotify = try #require(MainQueueInotify(watches: [(directory.path, UInt32(IN_MOVED_TO))]) { events in
            received += events.map(\.name)
        })
        defer { inotify.stop() }
        let temporary = directory.appendingPathComponent("settings.json.tmp")
        try Data("{}".utf8).write(to: temporary)
        _ = rename(temporary.path, directory.appendingPathComponent("settings.json").path)

        #expect(await eventually { received.contains("settings.json") })
    }

    /// `stop()` followed at once by a new watcher: the new inotify descriptor may get the number of the
    /// old one. A dispatch source cancels asynchronously, so closing the descriptor right after
    /// `cancel()` can leave the new source without events (libdispatch keeps one registration per
    /// descriptor number). The descriptor must be closed in the cancel handler.
    @Test func restartedWatcherStillReceivesEvents() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-mqi-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        for iteration in 0..<25 {
            let first = try #require(MainQueueInotify(watches: [(directory.path, UInt32(IN_CREATE))]) { _ in })
            first.stop()
            var received: [String] = []
            let second = try #require(MainQueueInotify(watches: [(directory.path, UInt32(IN_CREATE))]) { events in
                received += events.map(\.name)
            })
            let name = "file-\(iteration)"
            let descriptor = Glibc.open(directory.appendingPathComponent(name).path, O_CREAT | O_WRONLY, 0o600)
            _ = Glibc.close(descriptor)
            let arrived = await eventually(timeoutMilliseconds: 1000) { received.contains(name) }
            second.stop()
            #expect(arrived, "iteration \(iteration): the second watcher never saw \(name)")
            if !arrived { break }
        }
    }

    @Test func relevantEventsForPermissions() {
        #expect(LinuxPermissionObserver.isRelevant(InotifyEvent(mask: UInt32(IN_ATTRIB), name: "event4")))
        #expect(LinuxPermissionObserver.isRelevant(InotifyEvent(mask: UInt32(IN_ATTRIB), name: "")))
        #expect(LinuxPermissionObserver.isRelevant(InotifyEvent(mask: UInt32(IN_CREATE), name: "uinput")))
        #expect(LinuxPermissionObserver.isRelevant(InotifyEvent(mask: UInt32(IN_MOVED_TO), name: LinuxAccessSetup.ruleFileName)))
        #expect(LinuxPermissionObserver.isRelevant(InotifyEvent(mask: UInt32(IN_Q_OVERFLOW), name: "")))
        #expect(!LinuxPermissionObserver.isRelevant(InotifyEvent(mask: UInt32(IN_CREATE), name: "tty7")))
        #expect(!LinuxPermissionObserver.isRelevant(InotifyEvent(mask: UInt32(IN_CREATE), name: "60-other.rules")))
    }
}
#endif
