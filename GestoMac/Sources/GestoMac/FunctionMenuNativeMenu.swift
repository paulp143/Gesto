import AppKit
import GestoCore

/// Shows the function menu as a native `NSMenu` at the pointer (issue #318). macOS draws the menu, so it follows
/// the system appearance, including Liquid Glass on macOS 26, and handles the mouse, the keyboard and Escape itself.
/// Each item shows its SF Symbol and the keyboard shortcut as a hint. While the menu is open, a key press that matches
/// an item chooses it, as in any NSMenu; Escape is never a hint, because it closes the menu.
@MainActor
enum FunctionMenuNativeMenu {
    /// One item per entry, in the content's order. Choosing an item calls `choose` with that entry.
    static func makeMenu(for content: FunctionMenuContent, choose: @escaping @MainActor (FunctionMenuEntry) -> Void) -> NSMenu {
        let menu = NSMenu(title: Localization.text(de: "Funktionsmenü", en: "Function Menu"))
        menu.autoenablesItems = false
        for entry in content.entries {
            let target = FunctionMenuItemTarget(entry: entry, handler: choose)
            let hint = keyEquivalent(for: entry.keys)
            let item = NSMenuItem(
                title: entry.title,
                action: #selector(FunctionMenuItemTarget.chosen(_:)),
                keyEquivalent: hint.key == "\u{1b}" ? "" : hint.key
            )
            item.keyEquivalentModifierMask = hint.modifiers
            item.image = entry.icon.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
            item.target = target
            // `NSMenuItem.target` is weak; the represented object keeps the target alive while the menu exists.
            item.representedObject = target
            menu.addItem(item)
        }
        return menu
    }

    /// Opens the menu with its top-left corner at the pointer `anchor` (GesturePoint, y down). Returns when the
    /// menu closed; a chosen item has already been handed to `choose` by then.
    static func present(_ content: FunctionMenuContent, at anchor: GesturePoint, choose: @escaping @MainActor (FunctionMenuEntry) -> Void) {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let location = OverlayGeometry.appKitPoint(anchor, primaryScreenHeight: primaryHeight)
        makeMenu(for: content, choose: choose).popUp(positioning: nil, at: location, in: nil)
    }

    /// The key-equivalent hint of a shortcut: the character (lowercase) or the function-key scalar AppKit uses.
    static func keyEquivalent(for keys: KeyCombination) -> (key: String, modifiers: NSEvent.ModifierFlags) {
        let key: String
        switch keys.key {
        case .character(let character):
            key = String(character).lowercased()
        case .special(let special):
            key = specialKeyEquivalent(special)
        }
        var modifiers: NSEvent.ModifierFlags = []
        if keys.modifiers.contains(.command) { modifiers.insert(.command) }
        if keys.modifiers.contains(.shift) { modifiers.insert(.shift) }
        if keys.modifiers.contains(.option) { modifiers.insert(.option) }
        if keys.modifiers.contains(.control) { modifiers.insert(.control) }
        return (key, modifiers)
    }

    private static func specialKeyEquivalent(_ key: SpecialKey) -> String {
        func function(_ code: Int) -> String { String(Character(UnicodeScalar(UInt16(code))!)) }
        // No default: a new special key does not compile until it has a hint.
        switch key {
        case .leftArrow: return function(NSLeftArrowFunctionKey)
        case .rightArrow: return function(NSRightArrowFunctionKey)
        case .upArrow: return function(NSUpArrowFunctionKey)
        case .downArrow: return function(NSDownArrowFunctionKey)
        case .tab: return "\t"
        case .space: return " "
        case .escape: return "\u{1b}"
        case .pageUp: return function(NSPageUpFunctionKey)
        case .pageDown: return function(NSPageDownFunctionKey)
        case .home: return function(NSHomeFunctionKey)
        case .end: return function(NSEndFunctionKey)
        case .backspace: return "\u{8}"
        }
    }
}

/// Target of one function menu item. Holds the entry it stands for.
@MainActor
final class FunctionMenuItemTarget: NSObject {
    private let entry: FunctionMenuEntry
    private let handler: @MainActor (FunctionMenuEntry) -> Void

    init(entry: FunctionMenuEntry, handler: @escaping @MainActor (FunctionMenuEntry) -> Void) {
        self.entry = entry
        self.handler = handler
    }

    @objc func chosen(_ sender: NSMenuItem) {
        handler(entry)
    }
}
