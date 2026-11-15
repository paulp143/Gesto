import AppKit
import GestoCore
import os

/// macOS `GestureActionPerformer`: sends the action's keyboard shortcut to the frontmost app.
@MainActor
final class MacShortcutActionPerformer: GestureActionPerformer {
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "action")

    private let frontmostPID: @MainActor () -> pid_t?
    private let frontmostBundleIdentifier: @MainActor () -> String?
    private let ownPID: pid_t
    private let postKeystroke: @MainActor (ActionShortcut) -> Void

    init(
        frontmostPID: @escaping @MainActor () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier },
        frontmostBundleIdentifier: @escaping @MainActor () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier },
        ownPID: pid_t = ProcessInfo.processInfo.processIdentifier,
        postKeystroke: @escaping @MainActor (ActionShortcut) -> Void = { MacShortcutActionPerformer.post($0) }
    ) {
        self.frontmostPID = frontmostPID
        self.frontmostBundleIdentifier = frontmostBundleIdentifier
        self.ownPID = ownPID
        self.postKeystroke = postKeystroke
    }

    func perform(_ action: BoundAction) {
        guard let shortcut = ActionShortcut.shortcut(for: action) else {
            Self.logger.debug("No shortcut for \(action.description, privacy: .private)")
            return
        }
        let expectedQuitPID = action == .builtIn(.quitApp) ? frontmostPID() : nil
        // Deferred so the event-tap callback returns first and the mouse-up is handled
        // before the shortcut arrives. The task inherits the main actor.
        Task { [self] in
            if action == .builtIn(.quitApp) {
                let currentPID = frontmostPID()
                guard let currentPID, currentPID == expectedQuitPID, currentPID != ownPID else {
                    Self.logger.info("Skipped ⌘Q: frontmost app changed or is Gesto itself")
                    return
                }
            } else if action == .builtIn(.rename) {
                // Unmodified Return renames in Finder, but submits forms/commands in other apps.
                guard frontmostBundleIdentifier() == "com.apple.finder" else {
                    Self.logger.info("Skipped rename: frontmost app is not Finder")
                    return
                }
            }
            postKeystroke(shortcut)
        }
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
