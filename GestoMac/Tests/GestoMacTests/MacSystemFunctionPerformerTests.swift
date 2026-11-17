import AppKit
import GestoCore
import Testing

@MainActor
@Suite("MacSystemFunctionPerformer")
struct MacSystemFunctionPerformerTests {
    init() {
        // NSEvent creation needs an application object.
        _ = NSApplication.shared
    }

    @Test(arguments: [
        (SystemFunction.volumeUp, Int32?.some(0)),
        (.volumeDown, 1),
        (.toggleMute, 7),
        (.brightnessUp, 2),
        (.brightnessDown, 3),
        (.playPause, 16),
        (.missionControl, nil),
    ] as [(SystemFunction, Int32?)])
    func mediaKeyTypes(function: SystemFunction, expected: Int32?) {
        #expect(MacSystemFunctionPerformer.mediaKeyType(for: function) == expected)
    }

    @Test(arguments: [
        (Int32(0), true, 0x0A00),
        (0, false, 0x0B00),
        (3, true, 0x30A00),
        (7, false, 0x70B00),
    ] as [(Int32, Bool, Int)])
    func mediaKeyData(keyType: Int32, isDown: Bool, expected: Int) {
        #expect(MacSystemFunctionPerformer.mediaKeyData1(keyType: keyType, isDown: isDown) == expected)
    }

    @Test func mediaKeyEventIsSystemDefinedAndMarkedSynthetic() throws {
        // Created only, never posted: posting would change the volume of the machine running the tests.
        let event = try #require(MacSystemFunctionPerformer.mediaKeyEvent(keyType: 0, isDown: true))
        #expect(event.type.rawValue == 14)
        #expect(CGEventBridge.isSynthetic(event))
        let nsEvent = try #require(NSEvent(cgEvent: event))
        #expect(nsEvent.subtype.rawValue == 8)
        #expect(nsEvent.data1 == 0x0A00)
    }

    @Test func downAndUpDifferOnlyInTheState() throws {
        let downEvent = try #require(MacSystemFunctionPerformer.mediaKeyEvent(keyType: 2, isDown: true))
        let upEvent = try #require(MacSystemFunctionPerformer.mediaKeyEvent(keyType: 2, isDown: false))
        let down = try #require(NSEvent(cgEvent: downEvent))
        let up = try #require(NSEvent(cgEvent: upEvent))
        #expect(down.data1 >> 16 == up.data1 >> 16)
        #expect(down.data1 != up.data1)
    }

    // MARK: - perform

    /// Records what `perform` would do instead of posting events or starting apps.
    @MainActor
    private final class Sinks {
        var mediaKeys: [Int32] = []
        var missionControlOpens = 0
        lazy var performer = MacSystemFunctionPerformer(
            postMediaKey: { self.mediaKeys.append($0) },
            openMissionControl: { self.missionControlOpens += 1 }
        )

        /// Lets the deferred task of `perform` run.
        func settle() async {
            for _ in 0..<20 { await Task.yield() }
        }
    }

    @Test(arguments: [
        (SystemFunction.volumeUp, Int32(0)),
        (.volumeDown, 1),
        (.toggleMute, 7),
        (.brightnessUp, 2),
        (.brightnessDown, 3),
        (.playPause, 16),
    ] as [(SystemFunction, Int32)])
    func performPostsTheMediaKeyOnceAndNeverStartsMissionControl(function: SystemFunction, keyType: Int32) async {
        let sinks = Sinks()
        sinks.performer.perform(function)
        // Deferred: nothing happens before the caller returns to the run loop.
        #expect(sinks.mediaKeys.isEmpty)
        await sinks.settle()
        #expect(sinks.mediaKeys == [keyType])
        #expect(sinks.missionControlOpens == 0)
    }

    @Test func performOpensMissionControlOnceAndPostsNoKey() async {
        let sinks = Sinks()
        sinks.performer.perform(.missionControl)
        #expect(sinks.missionControlOpens == 0)
        await sinks.settle()
        #expect(sinks.missionControlOpens == 1)
        #expect(sinks.mediaKeys.isEmpty)
    }

    @Test func missionControlTargetsAreDocumented() {
        #expect(MacSystemFunctionPerformer.missionControlBundleIdentifier == "com.apple.exposelauncher")
        #expect(MacSystemFunctionPerformer.missionControlFallbackPath == "/System/Applications/Mission Control.app")
    }
}
