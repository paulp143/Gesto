#if os(Linux)
import CGestoGtk
import GestoLinuxKit
import GestoLinuxSystem

/// The layout a recorded combination is saved for (issue #345), in the order of `DaemonApp.updateKeyboardLayout`:
/// `GESTO_KEYBOARD_LAYOUT`, then the layout of the X server or the active input source of GNOME, then the system
/// default.
enum ActiveLayout {
    static func current(environment: [String: String]) -> LinuxKeyboardLayout {
        XKBLayoutNames.resolve(
            override: environment["GESTO_KEYBOARD_LAYOUT"],
            x11Layout: sessionLayoutName(LinuxSession(environment: environment)),
            systemDefault: StaticKeyboardLayout.systemDefaultLayoutName()
        )
    }

    private static func sessionLayoutName(_ session: LinuxSession) -> String? {
        switch session {
        case .x11:
            var buffer = [UInt8](repeating: 0, count: 256)
            let length = Int(gesto_x11_layout_rules(&buffer, Int32(buffer.count)))
            return XKBLayoutNames.layouts(fromRulesNames: Array(buffer.prefix(length))).first
        case .gnomeWayland:
            var buffer = [CChar](repeating: 0, count: 128)
            let length = Int(gesto_gnome_input_source(&buffer, Int32(buffer.count)))
            let id = String(decoding: buffer.prefix(length).map { UInt8(bitPattern: $0) }, as: UTF8.self)
            return XKBLayoutNames.layoutName(fromInputSource: id)
        case .wayland, .unknown:
            return nil
        }
    }
}
#endif
