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
        Row(action: .closeTab, character: "w", keyCode: kVK_ANSI_W, modifiers: [.maskCommand]),
        Row(action: .reopenTab, character: "t", keyCode: kVK_ANSI_T, modifiers: [.maskCommand, .maskShift]),
        Row(action: .closeWindow, character: "w", keyCode: kVK_ANSI_W, modifiers: [.maskCommand]),
        Row(action: .hideApp, character: "h", keyCode: kVK_ANSI_H, modifiers: [.maskCommand]),
        Row(action: .openSettings, character: ",", keyCode: kVK_ANSI_Comma, modifiers: [.maskCommand]),
        Row(action: .newWindow, character: "n", keyCode: kVK_ANSI_N, modifiers: [.maskCommand]),
        Row(action: .save, character: "s", keyCode: kVK_ANSI_S, modifiers: [.maskCommand]),
        Row(action: .saveAs, character: "s", keyCode: kVK_ANSI_S, modifiers: [.maskCommand, .maskShift]),
        Row(action: .newFolder, character: "n", keyCode: kVK_ANSI_N, modifiers: [.maskCommand, .maskShift]),
        Row(action: .selectAll, character: "a", keyCode: kVK_ANSI_A, modifiers: [.maskCommand]),
        Row(action: .copy, character: "c", keyCode: kVK_ANSI_C, modifiers: [.maskCommand]),
        Row(action: .paste, character: "v", keyCode: kVK_ANSI_V, modifiers: [.maskCommand]),
        Row(action: .cut, character: "x", keyCode: kVK_ANSI_X, modifiers: [.maskCommand]),
        Row(action: .italic, character: "i", keyCode: kVK_ANSI_I, modifiers: [.maskCommand]),
        Row(action: .toggleSidebar, character: "s", keyCode: kVK_ANSI_S, modifiers: [.maskCommand, .maskControl]),
        Row(action: .openHelp, character: "ß", keyCode: kVK_ANSI_Slash, modifiers: [.maskCommand, .maskShift]),
        Row(action: .find, character: "f", keyCode: kVK_ANSI_F, modifiers: [.maskCommand]),
        Row(action: .screenshot, character: "4", keyCode: kVK_ANSI_4, modifiers: [.maskCommand, .maskShift]),
    ]

    @Test("maps special-key built-in actions to their shortcuts")
    func mapsSpecialKeyActions() throws {
        let rename = try #require(ActionShortcut.shortcut(for: .rename))
        #expect(rename.characters.isEmpty)
        #expect(rename.fallbackKeyCode == CGKeyCode(kVK_Return))
        #expect(rename.modifiers.isEmpty)
        #expect(rename.keyGlyph == "⏎")

        let spotlight = try #require(ActionShortcut.shortcut(for: .spotlight))
        #expect(spotlight.characters.isEmpty)
        #expect(spotlight.fallbackKeyCode == CGKeyCode(kVK_Space))
        #expect(spotlight.modifiers == [.maskCommand])
        #expect(spotlight.keyGlyph == "␣")

        let switchApp = try #require(ActionShortcut.shortcut(for: .switchApp))
        #expect(switchApp.characters.isEmpty)
        #expect(switchApp.fallbackKeyCode == CGKeyCode(kVK_Tab))
        #expect(switchApp.modifiers == [.maskCommand])
        #expect(switchApp.keyGlyph == "⇥")
    }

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

    @Test func everyActionExceptAppLocalOnesHasAShortcut() {
        let withoutShortcut: Set<GestureAction> = [.openAppMenu, .openGestoSettings, .searchMenu, .appFunctionMenu]
        let withShortcut = GestureAction.allCases.filter { !withoutShortcut.contains($0) }
        #expect(withShortcut.allSatisfy { ActionShortcut.shortcut(for: $0) != nil })
    }

    @Test func openAppMenuHasNoShortcut() {
        #expect(ActionShortcut.shortcut(for: .openAppMenu) == nil)
        #expect(ActionShortcut.shortcut(for: .openGestoSettings) == nil)
        #expect(ActionShortcut.shortcut(for: BoundAction.activateApp(.finder)) == nil)
    }

    @Test func everyGlobalDefaultBindingHasAShortcut() {
        let withoutShortcut: Set<GestureAction> = [.openAppMenu, .openGestoSettings, .searchMenu, .appFunctionMenu]
        let actions = ActionMap.globalDefaults.bindings.values.filter { !withoutShortcut.contains($0) }
        #expect(!actions.isEmpty)
        #expect(actions.allSatisfy { ActionShortcut.shortcut(for: $0) != nil })
    }

    @Test func noShortcutUsesOptionOrFnAndOnlyToggleSidebarUsesControl() {
        let forbidden: CGEventFlags = [.maskAlternate, .maskSecondaryFn]
        for action in GestureAction.allCases {
            guard let shortcut = ActionShortcut.shortcut(for: action) else { continue }
            #expect(shortcut.modifiers.isDisjoint(with: forbidden), "\(action)")
            if action != .toggleSidebar {
                #expect(!shortcut.modifiers.contains(.maskControl), "\(action)")
            }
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

    @Test("close tab sends the same shortcut as close window")
    func closeTabSendsTheSameShortcutAsCloseWindow() throws {
        let closeTab = try #require(ActionShortcut.shortcut(for: .closeTab))
        let closeWindow = try #require(ActionShortcut.shortcut(for: .closeWindow))
        #expect(closeTab == closeWindow)
    }

    @Test("display text per action", arguments: [
        (GestureAction.back, "⌘[ / ⌘Ö"),
        (GestureAction.forward, "⌘] / ⌘Ä"),
        (GestureAction.undo, "⌘Z"),
        (GestureAction.redo, "⇧⌘Z"),
        (GestureAction.closeTab, "⌘W"),
        (GestureAction.reopenTab, "⇧⌘T"),
        (GestureAction.closeWindow, "⌘W"),
        (GestureAction.hideApp, "⌘H"),
        (GestureAction.openSettings, "⌘,"),
        (GestureAction.newWindow, "⌘N"),
        (GestureAction.save, "⌘S"),
        (GestureAction.saveAs, "⇧⌘S"),
        (GestureAction.newFolder, "⇧⌘N"),
        (GestureAction.rename, "⏎"),
        (GestureAction.selectAll, "⌘A"),
        (GestureAction.copy, "⌘C"),
        (GestureAction.paste, "⌘V"),
        (GestureAction.cut, "⌘X"),
        (GestureAction.italic, "⌘I"),
        (GestureAction.toggleSidebar, "⌃⌘S"),
        (GestureAction.openHelp, "⇧⌘?"),
        (GestureAction.spotlight, "⌘␣"),
        (GestureAction.find, "⌘F"),
        (GestureAction.switchApp, "⌘⇥"),
        (GestureAction.screenshot, "⇧⌘4"),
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

    @Test func postsRenameWhenFrontmostAppIsFinder() async {
        var posted: [ActionShortcut] = []
        let performer = MacShortcutActionPerformer(
            frontmostBundleIdentifier: { "com.apple.finder" },
            postKeystroke: { posted.append($0) }
        )
        performer.perform(.builtIn(.rename))
        await Task.yield()
        await Task.yield()
        #expect(posted == [ActionShortcut.shortcut(for: .rename)])
    }

    @Test(arguments: ["com.apple.Terminal", nil] as [String?])
    func skipsRenameWhenFrontmostAppIsNotFinder(bundleIdentifier: String?) async {
        var posted: [ActionShortcut] = []
        let performer = MacShortcutActionPerformer(
            frontmostBundleIdentifier: { bundleIdentifier },
            postKeystroke: { posted.append($0) }
        )
        performer.perform(.builtIn(.rename))
        await Task.yield()
        await Task.yield()
        #expect(posted.isEmpty)
    }
}
