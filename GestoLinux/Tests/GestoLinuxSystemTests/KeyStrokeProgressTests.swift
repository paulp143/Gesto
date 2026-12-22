#if os(Linux)
import GestoCore
import GestoLinuxKit
import Testing
@testable import GestoLinuxSystem

/// A key or modifier stroke reports its press like a button stroke: the HUD and the trail start with it. No mouse
/// moves here; the container has none.
@MainActor
@Suite("Key stroke progress")
struct KeyStrokeProgressTests {
    /// Progress and ends in the order they arrive.
    @MainActor
    private final class Reports {
        var all: [String] = []
    }

    private static func source(
        reportsProgress: Bool, reportsPresses: Bool = false, reports: Reports
    ) throws -> LinuxGestureInputSource {
        let source = LinuxGestureInputSource(
            configuration: RecognizerConfiguration(),
            grabsDevices: false,
            reportsProgress: reportsProgress,
            reportsPresses: reportsPresses,
            log: { _ in },
            onStrokeProgress: { reports.all.append($0 == .pressed ? "pressed" : "progress") },
            onStrokeEnd: { _ in reports.all.append("end") }
        )
        source.setTrigger(GestureTrigger(key: try #require(TriggerKey(code: 67, label: "F9"))))
        try source.start()
        return source
    }

    @Test func aPressedTriggerKeyReportsThePressOnceAndBeforeTheEnd() async throws {
        let reports = Reports()
        let source = try Self.source(reportsProgress: true, reports: reports)
        defer { source.stop() }
        for _ in 0..<2 {
            source.sendKeyInput(.keyDown(code: 67, modifiers: [], isRepeat: false))
            source.sendKeyInput(.keyDown(code: 67, modifiers: [], isRepeat: true))
            source.sendKeyInput(.keyUp(code: 67))
        }
        #expect(await eventually { reports.all.count >= 4 })
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(reports.all == ["pressed", "end", "pressed", "end"])
    }

    /// GNOME Wayland: the press runs a waiting action, with nothing to draw with.
    @Test func thePressAloneIsReportedOnceWhereTheDaemonAsksForIt() async throws {
        let reports = Reports()
        let source = try Self.source(reportsProgress: false, reportsPresses: true, reports: reports)
        defer { source.stop() }
        source.sendKeyInput(.keyDown(code: 67, modifiers: [], isRepeat: false))
        source.sendKeyInput(.keyUp(code: 67))
        #expect(await eventually { reports.all.count >= 2 })
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(reports.all == ["pressed", "end"])
    }

    @Test func withNothingToDrawNothingButTheEndIsReported() async throws {
        let reports = Reports()
        let source = try Self.source(reportsProgress: false, reports: reports)
        defer { source.stop() }
        source.sendKeyInput(.keyDown(code: 67, modifiers: [], isRepeat: false))
        source.sendKeyInput(.keyUp(code: 67))
        #expect(await eventually { !reports.all.isEmpty })
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(reports.all == ["end"])
    }
}
#endif
