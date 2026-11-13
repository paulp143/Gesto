import GestoCore
import os

/// macOS `GestureActionPerformer`: sends the action's keyboard shortcut to the frontmost app.
@MainActor
final class MacShortcutActionPerformer: GestureActionPerformer {
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "action")

    func perform(_ action: BoundAction) {
        guard let shortcut = ActionShortcut.shortcut(for: action) else {
            Self.logger.debug("No shortcut for \(action.description, privacy: .private)")
            return
        }
        // Deferred so the event-tap callback returns first and the mouse-up is handled
        // before the shortcut arrives. The task inherits the main actor.
        Task { Self.post(shortcut) }
    }

    private static func post(_ shortcut: ActionShortcut) {
        let keyCode = KeyboardLayoutResolver.keyCode(
            for: shortcut,
            in: KeyboardLayoutResolver.currentLayouts(),
            keyboardType: KeyboardLayoutResolver.currentKeyboardType
        )
        CGEventBridge.postKeystroke(keyCode: keyCode, flags: shortcut.modifiers)
    }
}
