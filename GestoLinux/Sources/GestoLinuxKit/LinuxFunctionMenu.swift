import GestoAgentProtocol
import GestoCore

/// The function menu's texts and rows on Linux (issue #318). The agent only shows what this produces; the keys stay
/// in the daemon, which sends them with the entries the menu was opened with.
public enum LinuxFunctionMenu {
    /// How long a hint stays in the HUD (as the search menu's hints).
    public static let hintMilliseconds = 2500
    /// The open line must stay below the agent's line limit, with room for the other fields.
    public static let maximumEncodedBytes = 15 * 1024

    /// HUD text when the source window changed before the choice.
    public static var windowChangedHint: String {
        Localization.text(
            de: "Funktionsmenü: Das Fenster hat gewechselt, kein Kürzel gesendet",
            en: "Function menu: the window changed, no shortcut sent"
        )
    }

    /// HUD text when Shift, Ctrl, Alt or AltGr is still held at the choice (the same rule as the search menu).
    public static var releaseModifiersHint: String {
        Localization.text(
            de: "Funktionsmenü: Bitte Umschalt-, Strg-, Alt- und AltGr-Taste loslassen",
            en: "Function menu: please release the Shift, Ctrl, Alt and AltGr keys"
        )
    }

    /// The entries Linux can send, in order, as many as fit into one open line (`maximumEncodedBytes`).
    public static func entries(for content: FunctionMenuContent) -> [FunctionMenuEntry] {
        var shown: [FunctionMenuEntry] = []
        for entry in content.entries where LinuxActionMap.isPerformable(.custom(entry.action)) {
            let candidate = shown + [entry]
            let line = AgentWireFormat.encode(.functionMenuOpen(id: 0, items: candidate.map(item(for:))))
            guard line.utf8.count <= maximumEncodedBytes else { break }
            shown = candidate
        }
        return shown
    }

    /// One row for the agent: the GTK icon (empty if none), the title and the shortcut text.
    public static func item(for entry: FunctionMenuEntry) -> FunctionMenuItem {
        let icon = entry.icon.flatMap(LinuxFunctionMenuIcons.gtkIconName(forSymbol:)) ?? ""
        return FunctionMenuItem(iconName: icon, title: entry.title, shortcutLabel: shortcutLabel(entry.keys))
    }

    /// "Strg+Umschalt+R" / "Ctrl+Shift+R". Order Strg, Alt, Umschalt, as the trigger texts. `.command` reads as Strg
    /// too, because `LinuxKeyStroke` sends Ctrl for it: the menu must show what is really sent.
    public static func shortcutLabel(_ keys: KeyCombination) -> String {
        shortcutLabel(keys, keyName: nil)
    }

    /// `name` replaces the name of the key, for a caller that knows the label of the pressed key (issue #345).
    static func shortcutLabel(_ keys: KeyCombination, keyName name: String?) -> String {
        var parts: [String] = []
        if keys.modifiers.contains(.control) || keys.modifiers.contains(.command) {
            parts.append(Localization.text(de: "Strg", en: "Ctrl"))
        }
        if keys.modifiers.contains(.option) { parts.append("Alt") }
        if keys.modifiers.contains(.shift) { parts.append(Localization.text(de: "Umschalt", en: "Shift")) }
        parts.append(name ?? keyName(keys.key))
        return parts.joined(separator: "+")
    }

    private static func keyName(_ key: ShortcutKey) -> String {
        switch key {
        case .character(let character):
            return String(character).uppercased()
        case .special(let special):
            // No default: a new special key does not compile until it has a label.
            switch special {
            case .leftArrow: return "←"
            case .rightArrow: return "→"
            case .upArrow: return "↑"
            case .downArrow: return "↓"
            case .tab: return "Tab"
            case .escape: return "Esc"
            case .space: return Localization.text(de: "Leertaste", en: "Space")
            case .pageUp: return Localization.text(de: "Bild↑", en: "Page Up")
            case .pageDown: return Localization.text(de: "Bild↓", en: "Page Down")
            case .home: return Localization.text(de: "Pos1", en: "Home")
            case .end: return Localization.text(de: "Ende", en: "End")
            case .backspace: return Localization.text(de: "Rücktaste", en: "Backspace")
            }
        }
    }
}
