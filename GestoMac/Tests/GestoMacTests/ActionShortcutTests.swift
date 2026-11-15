import Carbon.HIToolbox
import CoreGraphics
import GestoCore
import Testing

@Suite("ActionShortcut")
struct ActionShortcutTests {
    private struct Row: Sendable, CustomTestStringConvertible {
        let action: GestureAction
        let character: Unicode.Scalar
        let keyCode: Int
        let modifiers: CGEventFlags

        var testDescription: String { action.rawValue }
    }

    private static let rows: [Row] = [
        Row(action: .back, character: "[", keyCode: kVK_ANSI_LeftBracket, modifiers: [.maskCommand]),
        Row(action: .forward, character: "]", keyCode: kVK_ANSI_RightBracket, modifiers: [.maskCommand]),
        Row(action: .undo, character: "z", keyCode: kVK_ANSI_Z, modifiers: [.maskCommand]),
        Row(action: .redo, character: "z", keyCode: kVK_ANSI_Z, modifiers: [.maskCommand, .maskShift]),
        Row(action: .closeWindow, character: "w", keyCode: kVK_ANSI_W, modifiers: [.maskCommand]),
        Row(action: .openSettings, character: ",", keyCode: kVK_ANSI_Comma, modifiers: [.maskCommand]),
    ]

    @Test("maps each core action to its shortcut", arguments: rows)
    private func mapsAction(_ row: Row) throws {
        let shortcut = try #require(ActionShortcut.shortcut(for: row.action))
        #expect(shortcut.characters.first == UniChar(row.character.value))
        #expect(shortcut.fallbackKeyCode == CGKeyCode(row.keyCode))
        #expect(shortcut.modifiers == row.modifiers)
    }

    @Test func backFallsBackToLocalizedCharacterOfGermanApps() throws {
        // Finder and Safari use ⌘Ö for Back on German keyboards, where "[" is not typable.
        let back = try #require(ActionShortcut.shortcut(for: .back))
        #expect(back.characters == Array("[ö".utf16))
    }

    @Test func everyActionExceptTheMenuHasAShortcut() {
        let withShortcut = GestureAction.allCases.filter { $0 != .openAppMenu }
        #expect(withShortcut.allSatisfy { ActionShortcut.shortcut(for: $0) != nil })
    }

    @Test func openAppMenuHasNoShortcut() {
        #expect(ActionShortcut.shortcut(for: .openAppMenu) == nil)
    }

    @Test func everyGlobalDefaultBindingHasAShortcut() {
        let actions = ActionMap.globalDefaults.bindings.values.filter { $0 != .openAppMenu }
        #expect(!actions.isEmpty)
        #expect(actions.allSatisfy { ActionShortcut.shortcut(for: $0) != nil })
    }

    @Test func noShortcutUsesOptionControlOrFn() {
        let forbidden: CGEventFlags = [.maskAlternate, .maskControl, .maskSecondaryFn]
        for action in GestureAction.allCases {
            guard let shortcut = ActionShortcut.shortcut(for: action) else { continue }
            #expect(shortcut.modifiers.isDisjoint(with: forbidden), "\(action)")
        }
    }

    @Test func forwardFallsBackToLocalizedCharacterOfGermanApps() throws {
        // Finder and Safari use ⌘Ä for Forward on German keyboards, where "]" is not typable.
        let forward = try #require(ActionShortcut.shortcut(for: .forward))
        #expect(forward.characters == Array("]ä".utf16))
    }

    @Test func backAndForwardDifferOnlyInTheKey() throws {
        let back = try #require(ActionShortcut.shortcut(for: .back))
        let forward = try #require(ActionShortcut.shortcut(for: .forward))
        #expect(back.modifiers == forward.modifiers)
        #expect(back.fallbackKeyCode != forward.fallbackKeyCode)
    }

    @Test func undoAndRedoDifferOnlyInShift() throws {
        let undo = try #require(ActionShortcut.shortcut(for: .undo))
        let redo = try #require(ActionShortcut.shortcut(for: .redo))
        #expect(undo.characters == redo.characters)
        #expect(undo.fallbackKeyCode == redo.fallbackKeyCode)
        #expect(!undo.modifiers.contains(.maskShift))
        #expect(redo.modifiers.contains(.maskShift))
    }

    @Test("display text per action", arguments: [
        (GestureAction.back, "⌘[ / ⌘Ö"),
        (GestureAction.forward, "⌘] / ⌘Ä"),
        (GestureAction.undo, "⌘Z"),
        (GestureAction.redo, "⇧⌘Z"),
        (GestureAction.closeWindow, "⌘W"),
        (GestureAction.openSettings, "⌘,"),
    ])
    func displayText(_ action: GestureAction, _ text: String) throws {
        #expect(try #require(ActionShortcut.shortcut(for: action)).displayText == text)
    }

    @Test("modifier glyphs use menu order")
    func modifierGlyphsUseMenuOrder() {
        #expect(ActionShortcut.modifierGlyphs([.maskCommand, .maskShift, .maskAlternate, .maskControl]) == "⌃⌥⇧⌘")
        #expect(ActionShortcut.modifierGlyphs([]) == "")
    }

    @Test("displayText handles no characters and no modifiers")
    func displayTextEdgeCases() {
        #expect(ActionShortcut(characters: [], fallbackKeyCode: 0, modifiers: .maskCommand).displayText == "")
        #expect(ActionShortcut(characters: [0x7A], fallbackKeyCode: 6, modifiers: []).displayText == "Z")
    }

    @Test("system functions have no shortcut", arguments: SystemFunction.allCases)
    func systemFunctionsHaveNoShortcut(_ function: SystemFunction) {
        #expect(ActionShortcut.shortcut(for: BoundAction.system(function)) == nil)
    }

    @Test func quitAppSendsCommandQ() throws {
        let shortcut = try #require(ActionShortcut.shortcut(for: GestureAction.quitApp))
        #expect(shortcut.characters == Array("q".utf16))
        #expect(shortcut.fallbackKeyCode == CGKeyCode(kVK_ANSI_Q))
        #expect(shortcut.modifiers == [.maskCommand])
        #expect(shortcut.displayText == "⌘Q")
    }
}

@MainActor
@Suite("MacShortcutActionPerformer")
struct MacShortcutActionPerformerTests {
    @Test func postsQuitWhenFrontmostAppUnchangedAndNotOwnPID() async {
        var posted: [ActionShortcut] = []
        let performer = MacShortcutActionPerformer(
            frontmostPID: { 42 },
            ownPID: 99,
            postKeystroke: { posted.append($0) }
        )
        performer.perform(.builtIn(.quitApp))
        await Task.yield()
        await Task.yield()
        #expect(posted.count == 1)
    }

    @Test func skipsQuitWhenFrontmostAppChangesBeforePost() async {
        var currentPID: pid_t = 42
        var posted: [ActionShortcut] = []
        let performer = MacShortcutActionPerformer(
            frontmostPID: { currentPID },
            ownPID: 99,
            postKeystroke: { posted.append($0) }
        )
        performer.perform(.builtIn(.quitApp))
        currentPID = 77
        await Task.yield()
        await Task.yield()
        #expect(posted.isEmpty)
    }

    @Test func skipsQuitWhenFrontmostAppIsOwnPID() async {
        var posted: [ActionShortcut] = []
        let performer = MacShortcutActionPerformer(
            frontmostPID: { 99 },
            ownPID: 99,
            postKeystroke: { posted.append($0) }
        )
        performer.perform(.builtIn(.quitApp))
        await Task.yield()
        await Task.yield()
        #expect(posted.isEmpty)
    }
}
