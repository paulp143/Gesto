import SwiftUI
import GestoCore

@main
struct GestoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Gesto", systemImage: "hand.draw") {
            Text("Gesto \(GestoCore.version)")
            Divider()
            Button("Beenden") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
