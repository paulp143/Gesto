import SwiftUI

@main
struct GestoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            #if DEBUG
            StatusMenuContent(model: appDelegate.statusModel, recording: appDelegate.strokeRecording) {
                appDelegate.openAccessibilitySettings()
            }
            #else
            StatusMenuContent(model: appDelegate.statusModel) {
                appDelegate.openAccessibilitySettings()
            }
            #endif
        } label: {
            StatusMenuIcon(model: appDelegate.statusModel)
        }
    }
}
