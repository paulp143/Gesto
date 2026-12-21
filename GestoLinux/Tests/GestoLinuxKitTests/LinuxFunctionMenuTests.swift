import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Linux function menu texts")
struct LinuxFunctionMenuTests {
    private static func keys(_ key: ShortcutKey, _ modifiers: ShortcutModifiers) -> KeyCombination {
        KeyCombination(key: key, modifiers: modifiers)!
    }

    @Test func shortcutLabelGerman() {
        Localization.$override.withValue(.german) {
            let label = LinuxFunctionMenu.shortcutLabel(Self.keys(.character("r"), [.control, .shift]))
            #expect(label == "Strg+Umschalt+R")
        }
    }

    @Test func shortcutLabelEnglish() {
        Localization.$override.withValue(.english) {
            let label = LinuxFunctionMenu.shortcutLabel(Self.keys(.character("r"), [.control, .shift]))
            #expect(label == "Ctrl+Shift+R")
        }
    }

    @Test func specialKeyLabels() {
        Localization.$override.withValue(.german) {
            #expect(LinuxFunctionMenu.shortcutLabel(Self.keys(.special(.pageUp), [.control])) == "Strg+Bild↑")
            #expect(LinuxFunctionMenu.shortcutLabel(Self.keys(.special(.backspace), [.control])) == "Strg+Rücktaste")
            #expect(LinuxFunctionMenu.shortcutLabel(Self.keys(.special(.leftArrow), [.control])) == "Strg+←")
        }
        Localization.$override.withValue(.english) {
            #expect(LinuxFunctionMenu.shortcutLabel(Self.keys(.special(.pageDown), [.control])) == "Ctrl+Page Down")
            #expect(LinuxFunctionMenu.shortcutLabel(Self.keys(.special(.home), [.control])) == "Ctrl+Home")
        }
    }

    @Test func itemsStayBelowByteLimit() throws {
        let long = String(repeating: "W", count: 400)
        let entries = (0..<FunctionMenuEntry.maximumCount).map {
            FunctionMenuEntry(title: "\(long) \($0)", icon: "envelope", keys: Self.keys(.character("a"), [.control]))
        }
        let content = try #require(FunctionMenuContent(profile: ActionProfile(
            bundleIdentifier: "code", source: "code.json", bindings: ActionBindings(), menu: entries
        )))
        let shown = LinuxFunctionMenu.entries(for: content)
        #expect(!shown.isEmpty)
        #expect(shown.count <= FunctionMenuEntry.maximumCount)
        let line = AgentWireFormat.encode(.functionMenuOpen(id: 1, items: shown.map(LinuxFunctionMenu.item(for:))))
        #expect(line.utf8.count <= LinuxFunctionMenu.maximumEncodedBytes)
    }

    @Test func maximumCountMatchesCore() {
        #expect(FunctionMenuItem.maximumCount == FunctionMenuEntry.maximumCount)
    }
}

@Suite("Linux function menu icons")
struct LinuxFunctionMenuIconsTests {
    @Test func knownSymbolsMap() {
        #expect(LinuxFunctionMenuIcons.gtkIconName(forSymbol: "envelope") == "mail-unread-symbolic")
        #expect(LinuxFunctionMenuIcons.gtkIconName(forSymbol: "star") == "starred-symbolic")
    }

    @Test func unknownSymbolIsNil() {
        #expect(LinuxFunctionMenuIcons.gtkIconName(forSymbol: "no.such.symbol.x") == nil)
    }

    @Test func allNamesAreSymbolic() {
        for name in LinuxFunctionMenuIcons.table.values {
            #expect(name.hasSuffix("-symbolic"), "\(name) is not a symbolic icon name")
        }
    }
}
