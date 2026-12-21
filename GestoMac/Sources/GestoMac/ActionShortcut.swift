import Carbon.HIToolbox
import CoreGraphics
import GestoCore

/// macOS keyboard shortcut of a `GestureAction`, identified by the character its key types
/// while ⌘ is held, so it can be resolved on any keyboard layout before posting.
struct ActionShortcut: Equatable {
    /// Characters whose key triggers the shortcut while ⌘ is held, in order of preference; the
    /// first one a keyboard layout can type wins. Usually one, e.g. "z" for both ⌘Z and ⌘⇧Z.
    let characters: [UniChar]
    /// Virtual key code on the US ANSI layout. Used when no key of the current layout types
    /// any of `characters` (e.g. "[" on German).
    let fallbackKeyCode: CGKeyCode
    /// Shortcut modifiers. Built-in actions use `.maskCommand` and `.maskShift`; profile shortcuts may add `.maskControl` and `.maskAlternate`.
    let modifiers: CGEventFlags
    /// Glyph of a special key (issue #76), e.g. "→". `nil` for character shortcuts, whose
    /// `characters` are shown instead. Never posted.
    var keyGlyph: String? = nil

    /// ⌥⌘Space, the system shortcut "Finder-Suchfenster einblenden" (issue #229, search menu for Finder).
    static let finderSearchWindow = ActionShortcut(
        characters: [],
        fallbackKeyCode: SpecialKeyCode.keyCode(for: .space),
        modifiers: [.maskCommand, .maskAlternate],
        keyGlyph: SpecialKeyCode.glyph(for: .space)
    )

    /// Shortcut for `action`, or `nil` if the action has no keyboard shortcut on macOS.
    /// Exhaustive switch without `default`, so every new `GestureAction` needs an explicit decision.
    static func shortcut(for action: GestureAction) -> ActionShortcut? {
        switch action {
        case .back:
            ActionShortcut(
                // Finder and Safari localize Back to ⌘Ö on German keyboards, where "[" is not typable.
                characters: Array("[ö".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_LeftBracket),
                modifiers: [.maskCommand]
            )
        case .forward:
            ActionShortcut(
                // Finder and Safari localize Forward to ⌘Ä on German keyboards, where "]" is not typable.
                characters: Array("]ä".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_RightBracket),
                modifiers: [.maskCommand]
            )
        case .undo:
            ActionShortcut(
                characters: Array("z".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_Z),
                modifiers: [.maskCommand]
            )
        case .redo:
            ActionShortcut(
                characters: Array("z".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_Z),
                modifiers: [.maskCommand, .maskShift]
            )
        case .closeTab:
            ActionShortcut(
                characters: Array("w".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_W),
                modifiers: [.maskCommand]
            )
        case .reopenTab:
            ActionShortcut(
                characters: Array("t".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_T),
                modifiers: [.maskCommand, .maskShift]
            )
        case .closeWindow:
            ActionShortcut(
                characters: Array("w".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_W),
                modifiers: [.maskCommand]
            )
        case .hideApp:
            ActionShortcut(
                characters: Array("h".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_H),
                modifiers: [.maskCommand]
            )
        case .openSettings:
            ActionShortcut(
                characters: Array(",".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_Comma),
                modifiers: [.maskCommand]
            )
        case .openAppMenu:
            // Opens Gesto's own menu; no keyboard shortcut.
            nil
        case .searchMenu:
            // Opens Gesto's search menu; no keyboard shortcut.
            nil
        case .appFunctionMenu:
            // Opens Gesto's function menu; no keyboard shortcut.
            nil
        case .quitApp:
            ActionShortcut(characters: Array("q".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_Q), modifiers: [.maskCommand])
        case .newWindow:
            ActionShortcut(characters: Array("n".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_N), modifiers: [.maskCommand])
        case .save:
            ActionShortcut(characters: Array("s".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_S), modifiers: [.maskCommand])
        case .saveAs:
            ActionShortcut(characters: Array("s".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_S), modifiers: [.maskCommand, .maskShift])
        case .newFolder:
            ActionShortcut(characters: Array("n".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_N), modifiers: [.maskCommand, .maskShift])
        case .rename:
            ActionShortcut(characters: [], fallbackKeyCode: CGKeyCode(kVK_Return), modifiers: [], keyGlyph: "⏎")
        case .openGestoSettings:
            // Handled directly by Gesto via RoutingActionPerformer; no keyboard shortcut.
            nil
        case .selectAll:
            ActionShortcut(characters: Array("a".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_A), modifiers: [.maskCommand])
        case .copy:
            ActionShortcut(characters: Array("c".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_C), modifiers: [.maskCommand])
        case .paste:
            ActionShortcut(characters: Array("v".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_V), modifiers: [.maskCommand])
        case .cut:
            ActionShortcut(characters: Array("x".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_X), modifiers: [.maskCommand])
        case .italic:
            ActionShortcut(characters: Array("i".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_I), modifiers: [.maskCommand])
        case .toggleSidebar:
            ActionShortcut(characters: Array("s".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_S), modifiers: [.maskCommand, .maskControl])
        case .openHelp:
            ActionShortcut(
                // macOS Help is ⇧⌘? — on German QWERTZ that key types "ß" with ⌘ (kVK_ANSI_Minus);
                // on US it types "/" (kVK_ANSI_Slash). Try "ß" first so German doesn't match Keypad "/".
                characters: Array("ß/".utf16),
                fallbackKeyCode: CGKeyCode(kVK_ANSI_Slash),
                modifiers: [.maskCommand, .maskShift],
                keyGlyph: "?"
            )
        case .spotlight:
            ActionShortcut(
                characters: [],
                fallbackKeyCode: SpecialKeyCode.keyCode(for: .space),
                modifiers: [.maskCommand],
                keyGlyph: SpecialKeyCode.glyph(for: .space)
            )
        case .find:
            ActionShortcut(characters: Array("f".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_F), modifiers: [.maskCommand])
        case .switchApp:
            ActionShortcut(
                characters: [],
                fallbackKeyCode: SpecialKeyCode.keyCode(for: .tab),
                modifiers: [.maskCommand],
                keyGlyph: SpecialKeyCode.glyph(for: .tab)
            )
        case .screenshot:
            ActionShortcut(characters: Array("4".utf16), fallbackKeyCode: CGKeyCode(kVK_ANSI_4), modifiers: [.maskCommand, .maskShift])
        }
    }
}

extension ActionShortcut {
    /// Shortcut as shown in the gesture overview, e.g. "⌘Z" or "⇧⌘Z". Alternative characters
    /// are joined with " / ", so Back reads "⌘[ / ⌘Ö" and Forward "⌘] / ⌘Ä" (German layouts, see `shortcut(for:)`).
    /// Special keys show their glyph instead, e.g. "⌘⇥" (issue #76).
    var displayText: String {
        let glyphs = Self.modifierGlyphs(modifiers)
        if let keyGlyph { return glyphs + keyGlyph }
        return characters
            .map { glyphs + String(decoding: [$0], as: UTF16.self).uppercased() }
            .joined(separator: " / ")
    }

    /// Modifier glyphs in the order macOS menus use: ⌃⌥⇧⌘.
    static func modifierGlyphs(_ flags: CGEventFlags) -> String {
        var text = ""
        if flags.contains(.maskControl) { text += "⌃" }
        if flags.contains(.maskAlternate) { text += "⌥" }
        if flags.contains(.maskShift) { text += "⇧" }
        if flags.contains(.maskCommand) { text += "⌘" }
        return text
    }
}

extension ActionShortcut {
    /// Shortcut of a profile key combination. `nil` only if a printable key has no US ANSI key code,
    /// which cannot happen for a validated `KeyCombination`. Special keys (issue #76) carry no
    /// characters, so `KeyboardLayoutResolver` returns their fixed key code on every layout.
    init?(keys: KeyCombination) {
        switch keys.key {
        case .character(let character):
            guard let fallback = USANSIKeyCode.keyCode(for: character) else { return nil }
            self.init(
                characters: Array(String(character).utf16),
                fallbackKeyCode: fallback,
                modifiers: Self.eventFlags(keys.modifiers)
            )
        case .special(let special):
            self.init(
                characters: [],
                fallbackKeyCode: SpecialKeyCode.keyCode(for: special),
                modifiers: Self.eventFlags(keys.modifiers).union(SpecialKeyCode.implicitFlags(for: special)),
                keyGlyph: SpecialKeyCode.glyph(for: special)
            )
        }
    }

    /// Shortcut of a bound action: built-ins use `shortcut(for: GestureAction)`, profile
    /// shortcuts their key combination. System functions have none: `SystemFunctionPerformer`
    /// carries them out.
    static func shortcut(for action: BoundAction) -> ActionShortcut? {
        switch action {
        case .builtIn(let builtIn): shortcut(for: builtIn)
        case .custom(let custom): ActionShortcut(keys: custom.keys)
        case .system, .activateApp: nil
        }
    }

    /// CGEvent flags of platform-independent modifiers.
    static func eventFlags(_ modifiers: ShortcutModifiers) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        return flags
    }
}
