import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("LinuxActionPresentation")
struct LinuxActionPresentationTests {
    @Test func everyActionHasAUniqueTitle() {
        let titles = GestureAction.allCases.map { LinuxActionPresentation.title(for: $0) }
        #expect(titles.allSatisfy { !$0.isEmpty })
        #expect(Set(titles).count == titles.count)
    }

    @Test func everySystemFunctionHasATitle() {
        let titles = SystemFunction.allCases.map { LinuxActionPresentation.title(for: $0) }
        #expect(titles.allSatisfy { !$0.isEmpty })
        #expect(Set(titles).count == titles.count)
    }

    @Test func titlesMatchTheMacWording() {
        #expect(LinuxActionPresentation.title(for: GestureAction.undo) == "Rückgängig")
        #expect(LinuxActionPresentation.title(for: GestureAction.closeTab) == "Tab schließen")
        #expect(LinuxActionPresentation.title(for: SystemFunction.volumeUp) == "Lautstärke erhöhen")
    }

    @Test func boundActionTitles() throws {
        let keys = try #require(KeyCombination(key: "r", modifiers: .control))
        let app = try #require(LauncherApp(bundleIdentifier: "org.example.app", name: "Beispiel"))
        #expect(LinuxActionPresentation.title(for: BoundAction.builtIn(.copy)) == "Kopieren")
        #expect(LinuxActionPresentation.title(for: BoundAction.custom(CustomAction(title: "Reload", keys: keys))) == "Reload")
        #expect(LinuxActionPresentation.title(for: BoundAction.system(.playPause)) == "Play/Pause")
        #expect(LinuxActionPresentation.title(for: BoundAction.activateApp(app)) == "App aktivieren: Beispiel")
    }

    @Test func feedbackLabelNamesTheActionAndMarksSwitchedOffOnes() {
        #expect(LinuxActionPresentation.feedbackLabel(for: .enabled(.builtIn(.undo))) == "Rückgängig")
        #expect(LinuxActionPresentation.feedbackLabel(for: .disabled(.undo)) == "Rückgängig (aus)")
    }

    /// Linux has no quit action, so a pending confirmation never reaches the HUD; unbound gestures show nothing.
    @Test func feedbackLabelIsNilWithoutAnAction() {
        #expect(LinuxActionPresentation.feedbackLabel(for: .unbound) == nil)
        #expect(LinuxActionPresentation.feedbackLabel(for: .awaitingConfirmation(Gesture(.up, .down, .up, .right))) == nil)
        #expect(LinuxActionPresentation.feedbackLabel(for: .confirmationCancelled) == nil)
    }

    @Test func arrowsAreTheGestureDescription() {
        #expect(LinuxActionPresentation.arrows(Gesture(.up, .left)) == "↑←")
    }

    @Test func helpBarTitleNamesTheAppOnlyWithAProfile() {
        #expect(LinuxActionPresentation.helpBarTitle(appIdentifier: nil, hasProfile: false) == "Gesten")
        #expect(LinuxActionPresentation.helpBarTitle(appIdentifier: "xterm", hasProfile: false) == "Gesten")
        #expect(LinuxActionPresentation.helpBarTitle(appIdentifier: "firefox", hasProfile: true) == "Gesten · firefox")
    }

    @Test func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(LinuxActionPresentation.title(for: GestureAction.back) == "Back")
            #expect(LinuxActionPresentation.title(for: SystemFunction.toggleMute) == "Mute On/Off")
            #expect(LinuxActionPresentation.feedbackLabel(for: .disabled(.undo)) == "Undo (off)")
            #expect(LinuxActionPresentation.helpBarTitle(appIdentifier: nil, hasProfile: false) == "Gestures")
            #expect(LinuxActionPresentation.helpBarTitle(appIdentifier: "firefox", hasProfile: true) == "Gestures · firefox")
        }
    }
}
