import GestoCore
import Testing

@testable import GestoLinuxKit

/// The English texts of the Linux pane models (issue #265). The German texts are covered by each model's own tests;
/// the English texts equal the macOS ones where the models share a sentence (`OverlaySettingsText` and friends).
@Suite("Linux English texts")
struct EnglishTextsTests {
    @Test("Update pane")
    func updatePane() {
        Localization.$override.withValue(.english) {
            #expect(LinuxUpdatePaneModel.toggleTitle == "Check for Updates")
            #expect(LinuxUpdatePaneModel.checkNowTitle == "Check Now")
            #expect(LinuxUpdatePaneModel.installTitle == "Install Now")
            #expect(LinuxUpdatePaneModel.cancelTitle == "Cancel")
            #expect(LinuxUpdatePaneModel.openPageTitle == "Open Release Page")
            #expect(LinuxUpdatePaneModel.confirmButton == "Install and Restart")
            #expect(LinuxUpdatePaneModel.confirmMessage == "Gesto will quit and restart.")
            #expect(LinuxUpdatePaneModel.confirmTitle(version: "1.2.3") == "Install Gesto 1.2.3?")
            #expect(LinuxUpdatePaneModel.unavailableText == "Update check not reachable. Is Gesto running?")
            #expect(LinuxUpdatePaneModel.blockerText(.readOnlyVolume, isDebianPackage: false)
                == "Gesto is on a read-only volume and cannot update itself.")
            #expect(LinuxUpdatePaneModel.blockerText(.notDedicatedFolder, isDebianPackage: false)?
                .hasPrefix("The Gesto folder is not named “gesto”") == true)
            #expect(LinuxUpdatePaneModel.blockerText(.none, isDebianPackage: false) == nil)
        }
    }

    @Test("Trigger presentation")
    func triggerPresentation() throws {
        Localization.$override.withValue(.english) {
            #expect(LinuxTriggerPresentation.customChoiceTitle == "Custom Trigger …")
            #expect(LinuxTriggerPresentation.displayName(.secondaryButtonDrag) == "Right-click and drag")
            #expect(LinuxTriggerPresentation.displayName(.middleButtonDrag) == "Middle-click and drag")
            #expect(LinuxTriggerPresentation.displayName(.controlPrimaryButtonDrag) == "Ctrl + Left-click and drag")
            #expect(LinuxTriggerPresentation.displayName(.shiftPrimaryButtonDrag) == "Shift + Left-click and drag")
            #expect(LinuxTriggerPresentation.howTo(.secondaryButtonDrag) == "Hold the right mouse button, drag, release.")
            #expect(LinuxTriggerPresentation.howTo(.middleButtonDrag) == "Hold the middle mouse button, drag, release.")
            #expect(LinuxTriggerPresentation.waylandHint == "Under Wayland only mouse buttons without modifier keys work.")
            #expect(LinuxTriggerPresentation.message(.unsupportedKey) == "Gesto cannot replay this key.")
            #expect(LinuxTriggerPresentation.message(.singleModifier)
                == "A single modifier key is often pressed while typing. The gesture can start unintentionally.")
        }
        let combination = try #require(GestureTrigger(button: .middle, modifiers: [.command, .control, .option]))
        Localization.$override.withValue(.english) {
            #expect(LinuxTriggerPresentation.displayName(combination) == "Ctrl+Alt+Super + Middle-click and drag")
            #expect(LinuxTriggerPresentation.howTo(combination)
                == "Hold Ctrl+Alt+Super, click and drag with the middle mouse button, release.")
        }
    }

    @Test("Search menu pane and entries")
    func searchMenu() {
        Localization.$override.withValue(.english) {
            #expect(SearchMenuPaneModel.tabTitle == "Search Menu")
            #expect(SearchMenuPaneModel.addTitle == "Add Search Engine")
            #expect(SearchMenuPaneModel.resetTitle == "Restore Default")
            #expect(SearchMenuPaneModel.notFoundMessage == "The entry no longer exists.")
            #expect(SearchMenuPaneModel.saveFailedMessage == "The settings could not be saved.")
            #expect(SearchMenuPaneModel.footer.contains("never uses the clipboard"))
            #expect(SearchMenuPaneModel.footer.contains("“Files” opens a new file manager window"))
            #expect(LinuxSearchMenu.filesTitle == "Files")
            #expect(LinuxSearchMenu.filesNotReadyHint == "Search menu: “Files” was not ready, nothing typed")
            #expect(LinuxSearchMenu.openFailedHint == "Search menu: the search could not be opened")
        }
    }

    @Test("Appearance pane equals the macOS texts")
    func appearancePane() {
        Localization.$override.withValue(.english) {
            #expect(AppearancePaneModel.previewHint == "Drag the area to the position you want.")
            #expect(AppearancePaneModel.customPositionTitle == "Custom Position")
            #expect(AppearancePaneModel.accentToggleTitle == "Use accent color")
            #expect(AppearancePaneModel.toleranceSubtitle
                == "Distance the mouse has to travel before a new direction counts. Shorter movements count as a click.")
            #expect(AppearancePaneModel.waylandHint
                == "Under Wayland the HUD, line and help bar need GNOME. Here these settings only take effect under X11.")
        }
    }

    @Test("Problems and access")
    func problemsAndAccess() {
        Localization.$override.withValue(.english) {
            #expect(LinuxProblem.keyboardUnavailable.title == "Gesto cannot send keyboard shortcuts")
            #expect(LinuxProblem.readerStopped.title == "Gestures stopped working")
            #expect(LinuxProblem.readerStopped.body(executablePath: "/x/gesto") == "Gesto no longer reads the mouse. Restart Gesto.")
            #expect(LinuxAccessState.granted.explanation(executablePath: "/x/gesto") == "Access set up.")
            #expect(LinuxAccessState.reloginNeeded.explanation(executablePath: "/x/gesto")
                == "The rule is installed. Log out and back in once.")
            #expect(LinuxAccessState.setupNeeded.explanation(executablePath: "/x/gesto").hasPrefix("Gesto needs one-time access"))
        }
    }

    @Test("Daemon status and About")
    func statusAndAbout() {
        Localization.$override.withValue(.english) {
            #expect(DaemonStatusModel.statusText(.running) == "Gesto is running")
            #expect(DaemonStatusModel.statusText(.notRunning) == "Gesto is not running")
            #expect(DaemonStatusModel.startButtonTitle == "Start")
            #expect(DaemonStatusModel.exitText(code: 3, executablePath: "/x/gesto")
                == "Gesto quit (code 3). Run /x/gesto in a terminal to see the message.")
            #expect(DaemonStatusModel.exitText(code: -9, executablePath: "/x/gesto")
                == "Gesto quit unexpectedly. Run /x/gesto in a terminal to see the message.")
            #expect(DaemonStatusModel.spawnFailedText(executablePath: "/x/gesto")
                == "Gesto could not be started. Run /x/gesto in a terminal to see the message.")
            #expect(AboutPaneModel.privacyText == "Gesto collects no data and sends none to any online service.")
            #expect(AboutPaneModel.statisticsText == "On Linux, Gesto records no statistics.")
            #expect(AboutPaneModel.updateExceptionText.hasPrefix("The only exception is the update check under General › "))
        }
    }
}
