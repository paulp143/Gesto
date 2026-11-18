import SwiftUI

@main
struct GestoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            #if DEBUG
            StatusMenuContent(
                model: appDelegate.statusModel,
                settings: appDelegate.settingsModel,
                recording: appDelegate.strokeRecording,
                showHelpBar: { appDelegate.showHelpBarForFrontmostApp() },
                siteDiagnostics: appDelegate.siteDiagnostics,
                openAccessibilitySettings: { appDelegate.openAccessibilitySettings() },
                showSettingsWindow: { appDelegate.showSettingsWindow() },
                disableCurrentSite: { appDelegate.disableGesturesOnCurrentSite() }
            )
            #else
            StatusMenuContent(
                model: appDelegate.statusModel,
                settings: appDelegate.settingsModel,
                openAccessibilitySettings: { appDelegate.openAccessibilitySettings() },
                showSettingsWindow: { appDelegate.showSettingsWindow() },
                disableCurrentSite: { appDelegate.disableGesturesOnCurrentSite() }
            )
            #endif
        } label: {
            StatusMenuIcon(model: appDelegate.statusModel)
        }
    }
}
