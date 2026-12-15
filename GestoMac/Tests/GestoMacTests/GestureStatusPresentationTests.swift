import AppKit
import GestoCore
import Testing

@Suite("Gesture status presentation")
struct GestureStatusPresentationTests {
    @Test("German texts", arguments: [
        (GestureInputStatus.inactive, "Gesten inaktiv"),
        (GestureInputStatus.paused, "Gesten pausiert"),
        (GestureInputStatus.permissionMissing, "Berechtigung fehlt"),
        (GestureInputStatus.running, "Gesten aktiv"),
        (GestureInputStatus.unavailable, "Gesten nicht verfügbar"),
    ])
    func germanTexts(_ status: GestureInputStatus, _ text: String) {
        #expect(GestureStatusPresentation.text(for: status) == text)
    }

    @Test("every symbol exists", arguments: GestureInputStatus.allCases)
    func symbolExists(_ status: GestureInputStatus) {
        let name = GestureStatusPresentation.symbolName(for: status)
        #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil)
    }

    @Test("paused is distinguishable from running and missing permission")
    func pausedIsDistinguishable() {
        let paused = GestureStatusPresentation.symbolName(for: .paused)
        #expect(paused != GestureStatusPresentation.symbolName(for: .permissionMissing))
        #expect(paused != GestureStatusPresentation.symbolName(for: .running))
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(GestureStatusPresentation.text(for: .running) == "Gestures active")
            #expect(GestureStatusPresentation.text(for: .permissionMissing) == "Permission missing")
            #expect(GestureStatusPresentation.quitTitle == "Quit Gesto")
            #expect(GestureStatusPresentation.permissionPath == "System Settings → Privacy & Security → Accessibility")
        }
    }
}
