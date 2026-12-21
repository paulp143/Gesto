import AppKit
import GestoCore
import Testing

@MainActor
@Suite("Function menu native menu")
struct FunctionMenuNativeMenuTests {
    private static func entry(_ title: String, icon: String? = nil, _ key: Character = "n", _ modifiers: ShortcutModifiers = [.command]) -> FunctionMenuEntry {
        FunctionMenuEntry(title: title, icon: icon, keys: KeyCombination(key: key, modifiers: modifiers)!)
    }

    private static func content(_ entries: [FunctionMenuEntry]) -> FunctionMenuContent {
        FunctionMenuContent(profile: ActionProfile(
            bundleIdentifier: "com.apple.mail",
            source: "mail.json",
            bindings: ActionBindings(),
            menu: entries
        ))!
    }

    @Test func oneItemPerEntryInOrder() {
        let menu = FunctionMenuNativeMenu.makeMenu(
            for: Self.content([Self.entry("First"), Self.entry("Second")]),
            choose: { _ in }
        )
        #expect(menu.items.map(\.title) == ["First", "Second"])
    }

    @Test func knownSymbolGetsImage() {
        let menu = FunctionMenuNativeMenu.makeMenu(for: Self.content([Self.entry("Star", icon: "star")]), choose: { _ in })
        #expect(menu.items.first?.image != nil)
    }

    @Test func unknownSymbolHasNoImage() {
        let menu = FunctionMenuNativeMenu.makeMenu(for: Self.content([Self.entry("X", icon: "no.such.symbol.x")]), choose: { _ in })
        #expect(menu.items.first?.image == nil)
    }

    @Test func keyEquivalentForCharacterAndModifiers() {
        let keys = KeyCombination(key: "r", modifiers: [.shift, .command])!
        let equivalent = FunctionMenuNativeMenu.keyEquivalent(for: keys)
        #expect(equivalent.key == "r")
        #expect(equivalent.modifiers == [.shift, .command])
    }

    @Test func keyEquivalentForSpecialKeys() {
        let left = FunctionMenuNativeMenu.keyEquivalent(for: KeyCombination(special: .leftArrow, modifiers: [.command])!)
        #expect(left.key == String(Character(UnicodeScalar(UInt16(NSLeftArrowFunctionKey))!)))
        let backspace = FunctionMenuNativeMenu.keyEquivalent(for: KeyCombination(special: .backspace, modifiers: [.command])!)
        #expect(backspace.key == "\u{8}")
    }

    @Test func escapeEntryHasNoKeyEquivalent() {
        // Escape closes an NSMenu by itself; a key equivalent would fight with it (review finding).
        let escape = FunctionMenuEntry(title: "Close", icon: nil, keys: KeyCombination(special: .escape, modifiers: [.command])!)
        let menu = FunctionMenuNativeMenu.makeMenu(for: Self.content([escape]), choose: { _ in })
        #expect(menu.items.first?.keyEquivalent == "")
    }

    @Test func choosingItemCallsHandler() {
        var chosen: [FunctionMenuEntry] = []
        let menu = FunctionMenuNativeMenu.makeMenu(
            for: Self.content([Self.entry("First"), Self.entry("Second")]),
            choose: { chosen.append($0) }
        )
        let item = menu.items[1]
        (item.target as? FunctionMenuItemTarget)?.chosen(item)
        #expect(chosen.map(\.title) == ["Second"])
    }
}
