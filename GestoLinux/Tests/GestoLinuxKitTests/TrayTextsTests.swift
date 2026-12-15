import GestoCore
import Testing

@testable import GestoLinuxKit

@Suite("TrayTexts")
struct TrayTextsTests {
    @Test("German texts")
    func germanTexts() {
        Localization.$override.withValue(.german) {
            #expect(TrayTexts.settings == "Einstellungen…")
            #expect(TrayTexts.pauseGestures == "Gesten pausieren")
            #expect(TrayTexts.resumeGestures == "Gesten fortsetzen")
            #expect(TrayTexts.quit == "Gesto beenden")
            #expect(TrayTexts.tooltipActive == "Gesten aktiv")
            #expect(TrayTexts.tooltipPaused == "Gesten pausiert")
        }
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(TrayTexts.settings == "Settings…")
            #expect(TrayTexts.pauseGestures == "Pause Gestures")
            #expect(TrayTexts.resumeGestures == "Resume Gestures")
            #expect(TrayTexts.quit == "Quit Gesto")
            #expect(TrayTexts.tooltipActive == "Gestures active")
            #expect(TrayTexts.tooltipPaused == "Gestures paused")
        }
    }
}
