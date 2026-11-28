// Probe for issue #172: shows the HUD and the help bar so the focus behavior can be checked by hand on
// an X11 desktop before the agent is built on top of them. Removed once the agent exists (task 37).
#if os(Linux)
import CGestoGtk
import Foundation
import Glibc

/// Callbacks for GLib timers. Capture-free, so they convert to C function pointers.
enum Probe {
    static func say(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }

    static func showHelpBar() {
        let arrowTexts: [String] = ["←", "↑←", "←→"]
        let labelTexts: [String] = ["Zurück", "Rückgängig", "Tab schließen"]
        let arrows: [UnsafeMutablePointer<CChar>?] = arrowTexts.map { text in strdup(text) }
        let labels: [UnsafeMutablePointer<CChar>?] = labelTexts.map { text in strdup(text) }
        defer {
            arrows.forEach { free($0) }
            labels.forEach { free($0) }
        }
        let arrowPointers: [UnsafePointer<CChar>?] = arrows.map { $0.map { UnsafePointer($0) } }
        let labelPointers: [UnsafePointer<CChar>?] = labels.map { $0.map { UnsafePointer($0) } }
        gesto_help_bar_show("Gesten", arrowPointers, labelPointers, Int32(arrows.count), 8)
        say("help bar shown for 8 s")
    }
}

setenv("GSK_RENDERER", "cairo", 0)
setenv("GDK_BACKEND", "x11", 1)
gesto_init()
guard gesto_overlay_init() == 1 else {
    Probe.say("HUD needs an X11 session.")
    exit(2)
}
Probe.say("""
    The HUD stays for 30 s. Click into a text editor and type: the text must appear there.
    Click on the HUD: the click must reach the window below. The help bar appears after 10 s.
    """)
gesto_hud_show()
gesto_hud_update("↑←", "Rückgängig")
_ = gesto_timeout_once(10_000, { _ in Probe.showHelpBar() }, nil, nil)
_ = gesto_timeout_once(30_000, { _ in gesto_main_loop_quit() }, nil, nil)
gesto_main_loop_run()
exit(0)
#else
import Foundation

FileHandle.standardError.write(Data("gesto-hud-probe runs on Linux only.\n".utf8))
exit(1)
#endif
