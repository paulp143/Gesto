#if os(Linux)
import Foundation
import GestoLinuxKit

/// Keyboard layout where no X server reports it (Wayland, issue #170): the override variable or the
/// system default from `/etc/default/keyboard`, read once.
public enum StaticKeyboardLayout {
    /// First `XKBLAYOUT` entry of /etc/default/keyboard, `nil` if unreadable or absent.
    public static func systemDefaultLayoutName() -> String? {
        guard let text = try? String(contentsOfFile: "/etc/default/keyboard", encoding: .utf8) else { return nil }
        return XKBLayoutNames.layout(fromDefaultKeyboardFile: text)
    }

    /// `GESTO_KEYBOARD_LAYOUT` > system default > US.
    public static func resolve(environment: [String: String]) -> LinuxKeyboardLayout {
        XKBLayoutNames.resolve(
            override: environment["GESTO_KEYBOARD_LAYOUT"],
            x11Layout: nil,
            systemDefault: systemDefaultLayoutName()
        )
    }
}
#endif
