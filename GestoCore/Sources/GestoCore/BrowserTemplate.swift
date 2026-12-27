import Foundation

/// The browser gestures a marked app gets (plan 1.7.0, "Gemeinsames Browser-Profil"): the shortcuts that
/// work in most browsers, the inactive Stop Loading template and the small function menu, per platform.
///
/// Shipped browser profiles stay complete JSON files; a test compares them with this template.
/// A marked app uses this template directly, so it is never copied into the user's settings.
public struct BrowserTemplate: Sendable, Equatable {
    /// Gestures that switch tabs and reload, active.
    public let bindings: ActionBindings
    /// Inactive templates, e.g. Stop Loading; they become active only after the user activates them.
    public let templates: ActionBindings
    /// Entries of the function menu (↓→↓), in display order.
    public let menu: [FunctionMenuEntry]

    /// Lowercased bundle identifiers (macOS) or window classes (Linux) of browsers that ship a profile.
    private let browserIdentifiers: Set<String>

    private init(
        bindings: ActionBindings,
        templates: ActionBindings,
        menu: [FunctionMenuEntry],
        browserIdentifiers: Set<String>
    ) {
        self.bindings = bindings
        self.templates = templates
        self.menu = menu
        self.browserIdentifiers = browserIdentifiers
    }

    /// `true` if `bundleIdentifier` (macOS) or window class (Linux) is a browser with a shipped profile.
    /// Case does not matter.
    public func isBundledBrowser(_ bundleIdentifier: String) -> Bool {
        browserIdentifiers.contains(bundleIdentifier.lowercased())
    }

    /// macOS: ⌃⇥ and ⌃⇧⇥ switch tabs (they do not depend on the keyboard layout), ⌘R reloads, ⌘T opens a tab.
    public static let macOS = BrowserTemplate(
        bindings: ActionBindings([
            Gesture(.up, .left): customAction("Previous Tab", special: .tab, [.control, .shift]),
            Gesture(.up, .right): customAction("Next Tab", special: .tab, [.control]),
            Gesture(.left, .up): customAction("Reload", character: "r", [.command]),
            Gesture(.right, .up): customAction("New Tab", character: "t", [.command]),
        ]),
        templates: ActionBindings([
            Gesture(.down, .left): customAction("Stop Loading", special: .escape, []),
        ]),
        menu: [
            menuEntry("New Tab", "plus.square.on.square", character: "t", [.command]),
            menuEntry("Close Tab", "xmark", character: "w", [.command]),
            menuEntry("Reopen Closed Tab", "arrow.uturn.backward", character: "t", [.command, .shift]),
            menuEntry("Reload", "arrow.clockwise", character: "r", [.command]),
            menuEntry("Previous Tab", "chevron.left", special: .tab, [.control, .shift]),
            menuEntry("Next Tab", "chevron.right", special: .tab, [.control]),
        ],
        browserIdentifiers: ["com.apple.safari", "com.brave.browser", "com.google.chrome", "org.mozilla.firefox"]
    )

    /// Linux: Ctrl+Page Up and Ctrl+Page Down switch tabs, Ctrl+R reloads, Ctrl+T opens a tab.
    public static let linux = BrowserTemplate(
        bindings: ActionBindings([
            Gesture(.up, .left): customAction("Previous Tab", special: .pageUp, [.control]),
            Gesture(.up, .right): customAction("Next Tab", special: .pageDown, [.control]),
            Gesture(.left, .up): customAction("Reload", character: "r", [.control]),
            Gesture(.right, .up): customAction("New Tab", character: "t", [.control]),
        ]),
        templates: ActionBindings([
            Gesture(.down, .left): customAction("Stop Loading", special: .escape, []),
        ]),
        menu: [
            menuEntry("New Tab", "plus.square.on.square", character: "t", [.control]),
            menuEntry("Close Tab", "xmark", character: "w", [.control]),
            menuEntry("Reopen Closed Tab", "arrow.uturn.backward", character: "t", [.control, .shift]),
            menuEntry("Reload", "arrow.clockwise", character: "r", [.control]),
            menuEntry("Previous Tab", "chevron.left", special: .pageUp, [.control]),
            menuEntry("Next Tab", "chevron.right", special: .pageDown, [.control]),
        ],
        browserIdentifiers: ["brave-browser", "chromium", "chromium-browser", "firefox", "google-chrome"]
    )

    // The keys below are constants of this file; `preconditionFailure` only guards typos here, and the
    // tests check every one of them.

    private static func customAction(
        _ title: String,
        character: Character,
        _ modifiers: ShortcutModifiers
    ) -> BoundAction {
        .custom(CustomAction(title: title, keys: keys(character: character, modifiers)))
    }

    private static func customAction(
        _ title: String,
        special: SpecialKey,
        _ modifiers: ShortcutModifiers
    ) -> BoundAction {
        .custom(CustomAction(title: title, keys: keys(special: special, modifiers)))
    }

    private static func menuEntry(
        _ title: String,
        _ icon: String,
        character: Character,
        _ modifiers: ShortcutModifiers
    ) -> FunctionMenuEntry {
        FunctionMenuEntry(title: title, icon: icon, keys: keys(character: character, modifiers))
    }

    private static func menuEntry(
        _ title: String,
        _ icon: String,
        special: SpecialKey,
        _ modifiers: ShortcutModifiers
    ) -> FunctionMenuEntry {
        FunctionMenuEntry(title: title, icon: icon, keys: keys(special: special, modifiers))
    }

    private static func keys(character: Character, _ modifiers: ShortcutModifiers) -> KeyCombination {
        guard let combination = KeyCombination(key: character, modifiers: modifiers) else {
            preconditionFailure("Browser template key \(character) is not supported")
        }
        return combination
    }

    private static func keys(special: SpecialKey, _ modifiers: ShortcutModifiers) -> KeyCombination {
        guard let combination = KeyCombination(special: special, modifiers: modifiers) else {
            preconditionFailure("Browser template key \(special.rawValue) is not supported")
        }
        return combination
    }
}
