import Testing
@testable import GestoCore

@Suite("SystemFunction")
struct SystemFunctionTests {
    @Test func rawValuesAreStable() {
        #expect(SystemFunction.allCases.map(\.rawValue)
            == ["volumeUp", "volumeDown", "toggleMute", "brightnessUp", "brightnessDown", "missionControl"])
    }

    @Test func thereAreSixFunctions() {
        #expect(SystemFunction.allCases.count == 6)
    }

    @Test func rawValuesRoundTrip() {
        for function in SystemFunction.allCases {
            #expect(SystemFunction(rawValue: function.rawValue) == function)
        }
        #expect(SystemFunction(rawValue: "playPause") == nil)
    }
}
