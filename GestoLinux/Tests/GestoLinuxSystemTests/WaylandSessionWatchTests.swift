#if os(Linux)
import Foundation
import Glibc
import Testing
@testable import GestoLinuxSystem

/// A listening socket in a folder of its own, standing in for the compositor's.
@MainActor
final class FakeCompositor {
    let directory: String
    let path: String
    private let listening: Int32
    private var accepted: Int32 = -1

    init(name: String = "wayland-test") throws {
        var template = Array("/tmp/gesto-wayland-XXXXXX".utf8CString)
        directory = String(cString: try #require(mkdtemp(&template)))
        path = directory + "/" + name
        listening = try #require(UnixDomainSocket.listenAtomically(path: path))
    }

    var environment: [String: String] {
        ["XDG_RUNTIME_DIR": directory, "WAYLAND_DISPLAY": (path as NSString).lastPathComponent]
    }

    func acceptClient() async -> Bool {
        await eventually {
            if accepted < 0, let descriptor = UnixDomainSocket.accept(listening: listening) { accepted = descriptor }
            return accepted >= 0
        }
    }

    func sendSomething() {
        _ = UnixDomainSocket.sendLine("event\n", on: accepted)
    }

    func endSession() {
        if accepted >= 0 { _ = close(accepted) }
        accepted = -1
    }

    func tearDown() {
        endSession()
        _ = close(listening)
        try? FileManager.default.removeItem(atPath: directory)
    }
}

/// The end of the Wayland session, seen on a silent connection to the compositor.
@MainActor
@Suite("Wayland session watch")
struct WaylandSessionWatchTests {
    @MainActor
    private final class Count {
        var value = 0
    }

    @Test(arguments: [
        (["XDG_RUNTIME_DIR": "/run/x", "WAYLAND_DISPLAY": "wayland-1"], "/run/x/wayland-1"),
        (["XDG_RUNTIME_DIR": "/run/x/"], "/run/x/wayland-0"),
        (["XDG_RUNTIME_DIR": "/run/x", "WAYLAND_DISPLAY": ""], "/run/x/wayland-0"),
        (["WAYLAND_DISPLAY": "/somewhere/wayland-9"], "/somewhere/wayland-9"),
    ])
    func theSocketPathFollowsLibwayland(environment: [String: String], expected: String) {
        #expect(WaylandSessionWatch.socketPath(environment: environment) == expected)
    }

    @Test func thereIsNoSocketWithoutARuntimeFolder() {
        #expect(WaylandSessionWatch.socketPath(environment: ["WAYLAND_DISPLAY": "wayland-0"]) == nil)
        #expect(WaylandSessionWatch(environment: [:], onEnd: {}) == nil)
    }

    @Test func theEndOfTheCompositorIsReportedOnce() async throws {
        let compositor = try FakeCompositor()
        defer { compositor.tearDown() }
        let ends = Count()
        let watch = try #require(WaylandSessionWatch(environment: compositor.environment) { ends.value += 1 })
        #expect(await compositor.acceptClient())
        compositor.sendSomething()
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(ends.value == 0)
        compositor.endSession()
        #expect(await eventually { ends.value == 1 })
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(ends.value == 1)
        watch.stop()
    }

    @Test func aStoppedWatchReportsNothing() async throws {
        let compositor = try FakeCompositor()
        defer { compositor.tearDown() }
        let ends = Count()
        let watch = try #require(WaylandSessionWatch(environment: compositor.environment) { ends.value += 1 })
        #expect(await compositor.acceptClient())
        watch.stop()
        watch.stop()
        compositor.endSession()
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(ends.value == 0)
    }

    @Test func nothingListeningGivesNoWatch() throws {
        let compositor = try FakeCompositor()
        defer { compositor.tearDown() }
        #expect(WaylandSessionWatch(
            environment: ["XDG_RUNTIME_DIR": compositor.directory, "WAYLAND_DISPLAY": "wayland-none"], onEnd: {}
        ) == nil)
    }
}
#endif
