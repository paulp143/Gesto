import AppKit
import Carbon.HIToolbox
import GestoCore

/// One key press seen while recording a shortcut (issue #75); the character is already
/// resolved through the keyboard layout.
enum ShortcutKeyEvent: Equatable, Sendable {
    /// Escape without modifiers: cancels the recording.
    case escape
    /// Any other key. `character` is `nil` for keys without a supported character (keypad, F-keys).
    case key(character: Character?, modifiers: ShortcutModifiers)
    /// A layout-independent special key (issue #76), detected from the key code before the
    /// character and keypad paths.
    case special(SpecialKey, modifiers: ShortcutModifiers)
}

/// Installs and removes the key capture. A seam like `MouseDownTapDriver`, so the recording
/// model is testable without AppKit events.
struct ShortcutKeyDriver {
    /// Starts capturing key-down events of Gesto's own windows. `handler` returns `true` to
    /// swallow the event. Returns an opaque token, `nil` if capture could not start.
    let install: @MainActor (_ handler: @escaping @MainActor (ShortcutKeyEvent) -> Bool) -> AnyObject?
    let remove: @MainActor (AnyObject) -> Void

    /// Local `NSEvent` monitor for `.keyDown`, only while installed. Never a global monitor.
    static let system = ShortcutKeyDriver(
        install: { handler in
            let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                let swallow = MainActor.assumeIsolated { () -> Bool in
                    // Key repeat is swallowed and not reported.
                    if event.isARepeat { return true }
                    let character = KeyboardLayoutResolver.character(
                        forKeyCode: CGKeyCode(event.keyCode),
                        in: KeyboardLayoutResolver.currentLayouts(),
                        keyboardType: KeyboardLayoutResolver.currentKeyboardType
                    )
                    return handler(ShortcutKeyMonitor.keyEvent(
                        keyCode: event.keyCode,
                        modifierFlags: event.modifierFlags,
                        character: character
                    ))
                }
                return swallow ? nil : event
            }
            guard let monitor else { return nil }
            return LocalKeyMonitorToken(monitor: monitor)
        },
        remove: { token in
            guard let token = token as? LocalKeyMonitorToken else { return }
            NSEvent.removeMonitor(token.monitor)
        }
    )
}

extension ShortcutModifiers {
    /// ⌘, ⇧, ⌥ and ⌃ of `flags`; caps lock, fn and the rest are ignored.
    init(_ flags: NSEvent.ModifierFlags) {
        var modifiers: ShortcutModifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        self = modifiers
    }
}

enum ShortcutKeyMonitor {
    /// Pure mapping of one key-down event. Escape (`kVK_Escape`) without modifiers → `.escape`.
    /// Special key codes (`SpecialKeyCode`) → `.special`, checked before the keypad flag because
    /// arrow keys carry `.numericPad`. Keypad keys (`.numericPad`) → `.key(character: nil, …)`,
    /// because they would send the main-block key. Otherwise `.key(character: character, modifiers:)`.
    static func keyEvent(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags, character: Character?) -> ShortcutKeyEvent {
        let modifiers = ShortcutModifiers(modifierFlags)
        if keyCode == UInt16(kVK_Escape) && modifiers.isEmpty {
            return .escape
        }
        if let special = SpecialKeyCode.specialKey(forKeyCode: keyCode) {
            return .special(special, modifiers: modifiers)
        }
        if modifierFlags.contains(.numericPad) {
            return .key(character: nil, modifiers: modifiers)
        }
        return .key(character: character, modifiers: modifiers)
    }
}

/// Token of the local key monitor.
@MainActor
private final class LocalKeyMonitorToken {
    let monitor: Any

    init(monitor: Any) {
        self.monitor = monitor
    }
}
