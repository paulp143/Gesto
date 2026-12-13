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
                showWrappedSample: { appDelegate.showWrappedSample() },
                openAccessibilitySettings: { appDelegate.openAccessibilitySettings() },
                showSettingsWindow: { appDelegate.showSettingsWindow() },
                disableCurrentSite: { appDelegate.disableGesturesOnCurrentSite() },
                updateCheck: appDelegate.updateCheck
            )
            #else
            StatusMenuContent(
                model: appDelegate.statusModel,
                settings: appDelegate.settingsModel,
                openAccessibilitySettings: { appDelegate.openAccessibilitySettings() },
                showSettingsWindow: { appDelegate.showSettingsWindow() },
                disableCurrentSite: { appDelegate.disableGesturesOnCurrentSite() },
                updateCheck: appDelegate.updateCheck
            )
            #endif
        } label: {
            StatusMenuIcon(model: appDelegate.statusModel)
        }
    }
}
