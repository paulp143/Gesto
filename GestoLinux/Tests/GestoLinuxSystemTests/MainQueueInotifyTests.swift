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
