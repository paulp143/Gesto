import GestoCore
import Testing
@testable import GestoLinuxKit

/// The release gate of a modifier trigger's action (issue #282): the action waits until the trigger's modifiers
/// are released, so the physical keys do not merge with the shortcut.
@Suite("Modifier release gate")
struct ModifierReleaseGateTests {
    @Test func runsNowWithoutHeldModifiers() {
        var gate = ModifierReleaseGate()
        let step = gate.begin(required: [.control, .option], held: [])
        #expect(step == .runNow)
        #expect(!gate.isWaiting)
    }

    @Test func waitsThenRunsOnRelease() {
        var gate = ModifierReleaseGate()
        let step = gate.begin(required: [.control, .option], held: [.control, .option])
        #expect(step == .wait)
        #expect(gate.isWaiting)
        let stillHeld = gate.modifiersChanged(held: [.control])
        #expect(!stillHeld)
        let released = gate.modifiersChanged(held: [])
        #expect(released)
        #expect(!gate.isWaiting)
    }

    @Test func unknownHeldRunsNow() {
        var gate = ModifierReleaseGate()
        let step = gate.begin(required: [.control], held: nil)
        #expect(step == .runNow)
        #expect(!gate.isWaiting)
    }

    @Test func partialReleaseKeepsWaiting() {
        var gate = ModifierReleaseGate()
        _ = gate.begin(required: [.control, .option], held: [.control, .option])
        let partial = gate.modifiersChanged(held: [.option])
        #expect(!partial)
        #expect(gate.isWaiting)
    }

    @Test func flushRunsPending() {
        var gate = ModifierReleaseGate()
        _ = gate.begin(required: [.shift], held: [.shift])
        let flushed = gate.flush()
        #expect(flushed)
        #expect(!gate.isWaiting)
        let flushedAgain = gate.flush()
        #expect(!flushedAgain)
    }
}
