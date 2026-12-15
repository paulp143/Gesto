import SwiftUI

/// Started by `GestoLaunch`, which sets the UI language first (issue #264).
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
                previewWrappedCurrentYear: { appDelegate.previewWrappedCurrentYear() },
                sendTestWrappedNotification: { appDelegate.sendTestWrappedNotification() },
                openAccessibilitySettings: { appDelegate.openAccessibilitySettings() },
                showSettingsWindow: { appDelegate.showSettingsWindow() },
                disableCurrentSite: { appDelegate.disableGesturesOnCurrentSite() },
                updateCheck: appDelegate.updateCheck,
                wrappedMenu: appDelegate.wrappedMenu,
                openWrapped: { appDelegate.openWrapped(year: $0) }
            )
            #else
            StatusMenuContent(
                model: appDelegate.statusModel,
                settings: appDelegate.settingsModel,
                openAccessibilitySettings: { appDelegate.openAccessibilitySettings() },
                showSettingsWindow: { appDelegate.showSettingsWindow() },
                disableCurrentSite: { appDelegate.disableGesturesOnCurrentSite() },
                updateCheck: appDelegate.updateCheck,
                wrappedMenu: appDelegate.wrappedMenu,
                openWrapped: { appDelegate.openWrapped(year: $0) }
            )
            #endif
        } label: {
            StatusMenuIcon(model: appDelegate.statusModel)
        }
    }
}
