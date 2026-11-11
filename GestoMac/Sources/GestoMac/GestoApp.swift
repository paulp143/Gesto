import SwiftUI
import GestoCore

@main
struct GestoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            StatusMenuContent(model: appDelegate.statusModel) {
                appDelegate.openAccessibilitySettings()
            }
        } label: {
            StatusMenuIcon(model: appDelegate.statusModel)
        }
    }
}
