import Carbon.HIToolbox
import CoreGraphics
import Foundation
import GestoCore
import Testing

/// UCKeyTranslate keyboard types (KBGetLayoutType: 40 ANSI, 41 ISO, 42 JIS). Fixed so the
/// layout tables do not depend on the test machine's hardware keyboard.
private let ansiKeyboardType: UInt32 = 40
private let isoKeyboardType: UInt32 = 41
private let jisKeyboardType: UInt32 = 42

/// One built-in action on one layout: the candidate character that must match and its key code.
struct LayoutRow: Sendable, CustomTestStringConvertible {
    let action: GestureAction
    let character: Unicode.Scalar
    let keyCode: CGKeyCode

    var testDescription: String { "\(action.rawValue) \(character) -> \(keyCode)" }
}

/// Every built-in shortcut with characters on the US layout (issue #43).
private let usLayoutRows: [LayoutRow] = [
    LayoutRow(action: .back, character: "[", keyCode: 33),
    LayoutRow(action: .forward, character: "]", keyCode: 30),
    LayoutRow(action: .undo, character: "z", keyCode: 6),
    LayoutRow(action: .redo, character: "z", keyCode: 6),
    LayoutRow(action: .closeTab, character: "w", keyCode: 13),
    LayoutRow(action: .reopenTab, character: "t", keyCode: 17),
    LayoutRow(action: .closeWindow, character: "w", keyCode: 13),
    LayoutRow(action: .hideApp, character: "h", keyCode: 4),
    LayoutRow(action: .openSettings, character: ",", keyCode: 43),
    LayoutRow(action: .quitApp, character: "q", keyCode: 12),
    LayoutRow(action: .newWindow, character: "n", keyCode: 45),
    LayoutRow(action: .save, character: "s", keyCode: 1),
    LayoutRow(action: .saveAs, character: "s", keyCode: 1),
    LayoutRow(action: .newFolder, character: "n", keyCode: 45),
    LayoutRow(action: .selectAll, character: "a", keyCode: 0),
    LayoutRow(action: .copy, character: "c", keyCode: 8),
    LayoutRow(action: .paste, character: "v", keyCode: 9),
    LayoutRow(action: .cut, character: "x", keyCode: 7),
    LayoutRow(action: .italic, character: "i", keyCode: 34),
    LayoutRow(action: .toggleSidebar, character: "s", keyCode: 1),
    LayoutRow(action: .openHelp, character: "/", keyCode: 44),
    LayoutRow(action: .find, character: "f", keyCode: 3),
    LayoutRow(action: .screenshot, character: "4", keyCode: 21),
]

/// Every built-in shortcut with characters on the German layout. Back, Forward and Help use the
/// characters Finder and Safari show in their menus on German keyboards (⌘Ö, ⌘Ä, ⌘?), read via
/// AXMenuItemCmdChar for issue #43.
private let germanLayoutRows: [LayoutRow] = [
    LayoutRow(action: .back, character: "ö", keyCode: 41),
    LayoutRow(action: .forward, character: "ä", keyCode: 39),
    LayoutRow(action: .undo, character: "z", keyCode: 16),
    LayoutRow(action: .redo, character: "z", keyCode: 16),
    LayoutRow(action: .closeTab, character: "w", keyCode: 13),
    LayoutRow(action: .reopenTab, character: "t", keyCode: 17),
    LayoutRow(action: .closeWindow, character: "w", keyCode: 13),
    LayoutRow(action: .hideApp, character: "h", keyCode: 4),
    LayoutRow(action: .openSettings, character: ",", keyCode: 43),
    LayoutRow(action: .quitApp, character: "q", keyCode: 12),
    LayoutRow(action: .newWindow, character: "n", keyCode: 45),
    LayoutRow(action: .save, character: "s", keyCode: 1),
    LayoutRow(action: .saveAs, character: "s", keyCode: 1),
    LayoutRow(action: .newFolder, character: "n", keyCode: 45),
    LayoutRow(action: .selectAll, character: "a", keyCode: 0),
    LayoutRow(action: .copy, character: "c", keyCode: 8),
    LayoutRow(action: .paste, character: "v", keyCode: 9),
    LayoutRow(action: .cut, character: "x", keyCode: 7),
    LayoutRow(action: .italic, character: "i", keyCode: 34),
    LayoutRow(action: .toggleSidebar, character: "s", keyCode: 1),
    LayoutRow(action: .openHelp, character: "ß", keyCode: 27),
    LayoutRow(action: .find, character: "f", keyCode: 3),
    LayoutRow(action: .screenshot, character: "4", keyCode: 21),
]

/// Installed layouts other than US and German (all ship with macOS). Gesto has no tables for them;
/// shortcuts must still resolve to a real key or the US fallback (issue #43).
private let otherLayoutIDs = [
    "com.apple.keylayout.ABC",
    "com.apple.keylayout.British",
    "com.apple.keylayout.French",
    "com.apple.keylayout.Czech",
    "com.apple.keylayout.Russian",
    "com.apple.keylayout.Ukrainian",
    "com.apple.keylayout.Greek",
    "com.apple.keylayout.Hebrew",
    "com.apple.keylayout.Arabic",
    "com.apple.keylayout.Thai",
    "com.apple.keylayout.Dvorak",
    "com.apple.keylayout.Colemak",
    "com.apple.keylayout.Swedish-Pro",
    "com.apple.keylayout.Turkish",
]

@MainActor
@Suite("KeyboardLayoutResolver")
struct KeyboardLayoutResolverTests {
    struct Expectation: Sendable, CustomTestStringConvertible {
        let character: Unicode.Scalar
        let keyCode: CGKeyCode?

        var testDescription: String { "\(character) -> \(keyCode.map(String.init) ?? "nil")" }
    }

    private static let keyboardType = KeyboardLayoutResolver.currentKeyboardType

    /// 'uchr' data of an installed keyboard layout. macOS ships all layouts, so this works on
    /// machines that have only one layout enabled.
    private func layout(_ id: String) throws -> CFData {
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        let list = try #require(TISCreateInputSourceList(filter, true)?.takeRetainedValue())
        try #require(CFArrayGetCount(list) > 0)
        let source = unsafeBitCast(CFArrayGetValueAtIndex(list, 0), to: TISInputSource.self)
        let pointer = try #require(TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData))
        return Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue()
    }

    private func shortcut(_ action: GestureAction) throws -> ActionShortcut {
        try #require(ActionShortcut.shortcut(for: action))
    }

    @Test(
        "US layout types the shortcut characters on the US key positions",
        arguments: [
            Expectation(character: "z", keyCode: 6),
            Expectation(character: "w", keyCode: 13),
            Expectation(character: ",", keyCode: 43),
            Expectation(character: "[", keyCode: 33),
            Expectation(character: "]", keyCode: 30),
        ]
    )
    func usLayout(_ expectation: Expectation) throws {
        let data = try layout("com.apple.keylayout.US")
        let code = KeyboardLayoutResolver.keyCode(
            for: UniChar(expectation.character.value), in: data, keyboardType: Self.keyboardType)
        #expect(code == expectation.keyCode)
    }

    @Test(
        "German layout moves Z, and has no key for [",
        arguments: [
            Expectation(character: "z", keyCode: 16),
            Expectation(character: "w", keyCode: 13),
            Expectation(character: ",", keyCode: 43),
            Expectation(character: "[", keyCode: nil),
            Expectation(character: "]", keyCode: nil),
        ]
    )
    func germanLayout(_ expectation: Expectation) throws {
        let data = try layout("com.apple.keylayout.German")
        let code = KeyboardLayoutResolver.keyCode(
            for: UniChar(expectation.character.value), in: data, keyboardType: Self.keyboardType)
        #expect(code == expectation.keyCode)
    }

    @Test func russianLayoutUsesCommandState() throws {
        let data = try layout("com.apple.keylayout.Russian")
        let code = KeyboardLayoutResolver.keyCode(
            for: UniChar(UInt8(ascii: "z")), in: data, keyboardType: Self.keyboardType)
        #expect(code == 6)
    }

    @Test func untypableCharacterReturnsNil() throws {
        let data = try layout("com.apple.keylayout.US")
        let code = KeyboardLayoutResolver.keyCode(for: 0x2603, in: data, keyboardType: Self.keyboardType)
        #expect(code == nil)
    }

    @Test func openHelpResolvesToSlashOnUSAndMinusKeyOnGermanLayout() throws {
        let openHelp = try shortcut(.openHelp)
        let us = try layout("com.apple.keylayout.US")
        let german = try layout("com.apple.keylayout.German")
        #expect(KeyboardLayoutResolver.keyCode(for: openHelp, in: [us], keyboardType: Self.keyboardType) == CGKeyCode(kVK_ANSI_Slash))
        #expect(KeyboardLayoutResolver.keyCode(for: openHelp, in: [german], keyboardType: Self.keyboardType) == CGKeyCode(kVK_ANSI_Minus))
    }

    private static let specialKeyLayoutIDs = [
        "com.apple.keylayout.US",
        "com.apple.keylayout.German",
        "com.apple.keylayout.French",
        "com.apple.keylayout.Russian",
    ]

    @Test func specialKeysResolveToFixedCodeOnEveryLayout() throws {
        for id in Self.specialKeyLayoutIDs {
            let data = try layout(id)
            for key in SpecialKey.allCases {
                let keys = try #require(KeyCombination(special: key, modifiers: [.command]))
                let shortcut = try #require(ActionShortcut(keys: keys))
                let code = KeyboardLayoutResolver.keyCode(for: shortcut, in: [data], keyboardType: Self.keyboardType)
                #expect(code == SpecialKeyCode.keyCode(for: key), "\(key) on \(id)")
            }
        }
    }

    @Test func specialKeyCodesYieldNoSupportedCharacter() throws {
        for id in Self.specialKeyLayoutIDs {
            let data = try layout(id)
            for key in SpecialKey.allCases {
                let character = KeyboardLayoutResolver.character(
                    forKeyCode: SpecialKeyCode.keyCode(for: key), in: [data], keyboardType: Self.keyboardType)
                let isPrintable = character.map { KeyCombination.isSupportedKey($0) } ?? false
                #expect(!isPrintable, "\(key) on \(id) should not type a supported character")
            }
        }
    }

    @Test func emptyLayoutDataReturnsNil() {
        let code = KeyboardLayoutResolver.keyCode(
            for: UniChar(UInt8(ascii: "z")), in: Data() as CFData, keyboardType: Self.keyboardType)
        #expect(code == nil)
    }

    @Test func germanUndoResolvesToPhysicalZ() throws {
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.undo), in: [try layout("com.apple.keylayout.German")], keyboardType: Self.keyboardType)
        #expect(code == 16)
    }

    @Test func germanBackResolvesToLocalizedOeKey() throws {
        // Finder and Safari show ⌘Ö for Back on German keyboards.
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.back), in: [try layout("com.apple.keylayout.German")], keyboardType: Self.keyboardType)
        #expect(code == 41)
    }

    @Test func usBackResolvesToBracketKey() throws {
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.back), in: [try layout("com.apple.keylayout.US")], keyboardType: Self.keyboardType)
        #expect(code == 33)
    }

    @Test func germanForwardResolvesToLocalizedAeKey() throws {
        // Finder and Safari show ⌘Ä for Forward on German keyboards.
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.forward), in: [try layout("com.apple.keylayout.German")], keyboardType: Self.keyboardType)
        #expect(code == 39)
    }

    @Test func usForwardResolvesToBracketKey() throws {
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.forward), in: [try layout("com.apple.keylayout.US")], keyboardType: Self.keyboardType)
        #expect(code == 30)
    }

    @Test func noLayoutsUseFallbackForForward() throws {
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.forward), in: [], keyboardType: Self.keyboardType)
        #expect(code == 30)
    }

    @Test func secondLayoutIsUsedForForwardWhenFirstHasNoMatch() throws {
        let layouts = [try layout("com.apple.keylayout.French"), try layout("com.apple.keylayout.US")]
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.forward), in: layouts, keyboardType: Self.keyboardType)
        #expect(code == 30)
    }

    @Test func firstLayoutWinsBeforeLaterLayouts() throws {
        let layouts = [try layout("com.apple.keylayout.German"), try layout("com.apple.keylayout.US")]
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.back), in: layouts, keyboardType: Self.keyboardType)
        #expect(code == 41)
    }

    @Test func secondLayoutIsUsedWhenFirstHasNoMatch() throws {
        let layouts = [try layout("com.apple.keylayout.French"), try layout("com.apple.keylayout.US")]
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.back), in: layouts, keyboardType: Self.keyboardType)
        #expect(code == 33)
    }

    @Test func noLayoutsUseFallbackForBack() throws {
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.back), in: [], keyboardType: Self.keyboardType)
        #expect(code == 33)
    }

    @Test func noLayoutsUseFallback() throws {
        let code = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.closeWindow), in: [], keyboardType: Self.keyboardType)
        #expect(code == 13)
    }

    @Test func redoResolvesToSameKeyAsUndoOnGermanLayout() throws {
        let layouts = [try layout("com.apple.keylayout.German")]
        let undo = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.undo), in: layouts, keyboardType: Self.keyboardType)
        let redo = KeyboardLayoutResolver.keyCode(
            for: try shortcut(.redo), in: layouts, keyboardType: Self.keyboardType)
        #expect(undo == 16)
        #expect(redo == undo)
    }

    @Test func firstCharacterWinsOverLaterCharacterOnSameLayout() throws {
        let candidates = ActionShortcut(
            characters: Array("xz".utf16), fallbackKeyCode: 99, modifiers: [.maskCommand])
        let code = KeyboardLayoutResolver.keyCode(
            for: candidates, in: [try layout("com.apple.keylayout.US")], keyboardType: Self.keyboardType)
        #expect(code == 7)
    }

    @Test func emptyCharacterListUsesFallback() throws {
        let none = ActionShortcut(characters: [], fallbackKeyCode: 99, modifiers: [.maskCommand])
        let code = KeyboardLayoutResolver.keyCode(
            for: none, in: [try layout("com.apple.keylayout.US")], keyboardType: Self.keyboardType)
        #expect(code == 99)
    }

    @Test func layoutWithoutAnyCandidateUsesFallback() throws {
        let untypable = ActionShortcut(characters: [0x2603], fallbackKeyCode: 99, modifiers: [.maskCommand])
        let code = KeyboardLayoutResolver.keyCode(
            for: untypable, in: [try layout("com.apple.keylayout.US")], keyboardType: Self.keyboardType)
        #expect(code == 99)
    }

    /// ⌃- ("Go Back" in the VS Code profile). Only the character matters for the lookup, so it
    /// resolves like any other profile key.
    private func goBackShortcut() throws -> ActionShortcut {
        let keys = try #require(KeyCombination(key: "-", modifiers: [.control]))
        return try #require(ActionShortcut(keys: keys))
    }

    @Test func germanMinusResolvesToThePhysicalSlashKey() throws {
        let code = KeyboardLayoutResolver.keyCode(
            for: try goBackShortcut(), in: [try layout("com.apple.keylayout.German")], keyboardType: Self.keyboardType)
        #expect(code == 44)
    }

    @Test func usMinusResolvesToTheMinusKey() throws {
        let code = KeyboardLayoutResolver.keyCode(
            for: try goBackShortcut(), in: [try layout("com.apple.keylayout.US")], keyboardType: Self.keyboardType)
        #expect(code == 27)
    }

    @Test func noLayoutsUseTheMinusFallback() throws {
        let code = KeyboardLayoutResolver.keyCode(
            for: try goBackShortcut(), in: [], keyboardType: Self.keyboardType)
        #expect(code == 27)
    }

    /// Shortcuts of the Finder profile (⌘I, ⌘C, ⌥⌘V).
    private func finderShortcut(_ key: Character, _ modifiers: ShortcutModifiers) throws -> ActionShortcut {
        let keys = try #require(KeyCombination(key: key, modifiers: modifiers))
        return try #require(ActionShortcut(keys: keys))
    }

    @Test func germanFinderKeysStayOnTheirUSPositions() throws {
        let german = [try layout("com.apple.keylayout.German")]
        let info = KeyboardLayoutResolver.keyCode(
            for: try finderShortcut("i", [.command]), in: german, keyboardType: Self.keyboardType)
        let copy = KeyboardLayoutResolver.keyCode(
            for: try finderShortcut("c", [.command]), in: german, keyboardType: Self.keyboardType)
        let move = KeyboardLayoutResolver.keyCode(
            for: try finderShortcut("v", [.option, .command]), in: german, keyboardType: Self.keyboardType)
        #expect(info == 34)
        #expect(copy == 8)
        #expect(move == 9)
    }

    /// The lookup uses only the ⌘ state, so ⌥ in a profile shortcut never changes the key.
    @Test func optionDoesNotChangeTheResolvedKey() throws {
        for id in ["com.apple.keylayout.German", "com.apple.keylayout.US"] {
            let layouts = [try layout(id)]
            let plain = KeyboardLayoutResolver.keyCode(
                for: try finderShortcut("v", [.command]), in: layouts, keyboardType: Self.keyboardType)
            let withOption = KeyboardLayoutResolver.keyCode(
                for: try finderShortcut("v", [.option, .command]), in: layouts, keyboardType: Self.keyboardType)
            #expect(plain == 9, "\(id)")
            #expect(withOption == plain, "\(id)")
        }
    }

    /// The lookup ignores ⇧, so Go Forward (⌃⇧-) resolves to the same key as Go Back (⌃-).
    @Test func goForwardResolvesLikeGoBack() throws {
        let keys = try #require(KeyCombination(key: "-", modifiers: [.control, .shift]))
        let goForward = try #require(ActionShortcut(keys: keys))
        let goBack = try goBackShortcut()
        for (id, expected) in [("com.apple.keylayout.German", CGKeyCode(44)), ("com.apple.keylayout.US", CGKeyCode(27))] {
            let layouts = [try layout(id)]
            let forwardCode = KeyboardLayoutResolver.keyCode(for: goForward, in: layouts, keyboardType: Self.keyboardType)
            let backCode = KeyboardLayoutResolver.keyCode(for: goBack, in: layouts, keyboardType: Self.keyboardType)
            #expect(forwardCode == backCode, "\(id)")
            #expect(forwardCode == expected, "\(id)")
        }
    }

    @Test func currentLayoutsIsNotEmpty() {
        #expect(!KeyboardLayoutResolver.currentLayouts().isEmpty)
    }

    @Test(
        arguments: [
            (CGKeyCode(6), Character("z")),
            (CGKeyCode(13), Character("w")),
            (CGKeyCode(15), Character("r")),
            (CGKeyCode(43), Character(",")),
            (CGKeyCode(33), Character("[")),
        ]
    )
    func characterForKeyCodeOnUSLayout(keyCode: CGKeyCode, expected: Character) throws {
        let data = try layout("com.apple.keylayout.US")
        #expect(KeyboardLayoutResolver.character(forKeyCode: keyCode, in: data, keyboardType: Self.keyboardType) == expected)
        #expect(KeyboardLayoutResolver.character(forKeyCode: keyCode, in: [data], keyboardType: Self.keyboardType) == expected)
    }

    @Test func characterForKeyCodeOnGermanLayout() throws {
        let data = try layout("com.apple.keylayout.German")
        #expect(KeyboardLayoutResolver.character(forKeyCode: 16, in: data, keyboardType: Self.keyboardType) == "z")
        #expect(KeyboardLayoutResolver.character(forKeyCode: 16, in: [data], keyboardType: Self.keyboardType) == "z")
        #expect(KeyboardLayoutResolver.character(forKeyCode: 6, in: data, keyboardType: Self.keyboardType) == "y")
        #expect(KeyboardLayoutResolver.character(forKeyCode: 6, in: [data], keyboardType: Self.keyboardType) == "y")
    }

    @Test func germanUmlautKeyIsUnsupported() throws {
        let data = try layout("com.apple.keylayout.German")
        #expect(KeyboardLayoutResolver.character(forKeyCode: 33, in: [data], keyboardType: Self.keyboardType) == nil)
    }

    @Test func fallsBackToNextLayout() throws {
        let layouts = [try layout("com.apple.keylayout.German"), try layout("com.apple.keylayout.US")]
        #expect(KeyboardLayoutResolver.character(forKeyCode: 33, in: layouts, keyboardType: Self.keyboardType) == "[")
    }

    @Test func arrowKeyHasNoCharacter() throws {
        let data = try layout("com.apple.keylayout.US")
        #expect(KeyboardLayoutResolver.character(forKeyCode: 123, in: [data], keyboardType: Self.keyboardType) == nil)
    }

    @Test func emptyLayoutDataHasNoCharacter() {
        #expect(KeyboardLayoutResolver.character(forKeyCode: 6, in: Data() as CFData, keyboardType: Self.keyboardType) == nil)
    }

    @Test func roundTripsEverySupportedKeyOnUS() throws {
        let us = try layout("com.apple.keylayout.US")
        for key in KeyCombination.supportedKeys {
            let scalar = try #require(key.unicodeScalars.first)
            let code = try #require(KeyboardLayoutResolver.keyCode(
                for: UniChar(scalar.value), in: us, keyboardType: Self.keyboardType))
            #expect(KeyboardLayoutResolver.character(forKeyCode: code, in: us, keyboardType: Self.keyboardType) == key)
            #expect(KeyboardLayoutResolver.character(forKeyCode: code, in: [us], keyboardType: Self.keyboardType) == key)
        }
    }

    // MARK: - Built-in shortcuts per layout (issue #43)

    /// Checks that `row.character` is a candidate of the action, that no earlier candidate is
    /// typable on the layout, and that both lookups land on `row.keyCode`. Together this proves
    /// the key comes from the layout and not from `fallbackKeyCode`.
    private func expectResolvedOnLayout(_ row: LayoutRow, layoutID: String, keyboardType: UInt32) throws {
        let data = try layout(layoutID)
        let entry = try shortcut(row.action)
        let character = UniChar(row.character.value)
        let index = try #require(
            entry.characters.firstIndex(of: character),
            "\(row.action.rawValue) has no candidate \(row.character)"
        )
        for earlier in entry.characters[..<index] {
            #expect(
                KeyboardLayoutResolver.keyCode(for: earlier, in: data, keyboardType: keyboardType) == nil,
                "\(row.action.rawValue): an earlier candidate is typable on \(layoutID)"
            )
        }
        #expect(KeyboardLayoutResolver.keyCode(for: character, in: data, keyboardType: keyboardType) == row.keyCode)
        #expect(KeyboardLayoutResolver.keyCode(for: entry, in: [data], keyboardType: keyboardType) == row.keyCode)
    }

    @Test(
        "US layout resolves every built-in shortcut on the layout",
        arguments: usLayoutRows, [ansiKeyboardType, isoKeyboardType]
    )
    func usBuiltIns(_ row: LayoutRow, keyboardType: UInt32) throws {
        try expectResolvedOnLayout(row, layoutID: "com.apple.keylayout.US", keyboardType: keyboardType)
    }

    @Test(
        "German layout resolves every built-in shortcut on the layout",
        arguments: germanLayoutRows, [ansiKeyboardType, isoKeyboardType]
    )
    func germanBuiltIns(_ row: LayoutRow, keyboardType: UInt32) throws {
        try expectResolvedOnLayout(row, layoutID: "com.apple.keylayout.German", keyboardType: keyboardType)
    }

    @Test func layoutTablesCoverEveryBuiltInWithCharacters() {
        let withCharacters = Set(GestureAction.allCases.filter {
            !(ActionShortcut.shortcut(for: $0)?.characters.isEmpty ?? true)
        })
        #expect(withCharacters.count == 23)
        #expect(Set(usLayoutRows.map(\.action)) == withCharacters)
        #expect(Set(germanLayoutRows.map(\.action)) == withCharacters)
        #expect(usLayoutRows.count == withCharacters.count)
        #expect(germanLayoutRows.count == withCharacters.count)
    }

    // MARK: - Fallback on other layouts (issue #43)

    @Test(arguments: otherLayoutIDs + ["com.apple.keylayout.US", "com.apple.keylayout.German"])
    func everyBuiltInResolvesToARealKeyOrTheFallback(layoutID: String) throws {
        let data = try layout(layoutID)
        for action in GestureAction.allCases {
            guard let entry = ActionShortcut.shortcut(for: action) else { continue }
            for keyboardType in [ansiKeyboardType, isoKeyboardType, jisKeyboardType] {
                let code = KeyboardLayoutResolver.keyCode(for: entry, in: [data], keyboardType: keyboardType)
                #expect(code < 128, "\(action.rawValue) on \(layoutID), type \(keyboardType)")
                if entry.characters.isEmpty {
                    #expect(code == entry.fallbackKeyCode, "\(action.rawValue) on \(layoutID)")
                } else if code != entry.fallbackKeyCode {
                    let typesCandidate = entry.characters.contains {
                        KeyboardLayoutResolver.keyCode(for: $0, in: data, keyboardType: keyboardType) == code
                    }
                    #expect(
                        typesCandidate,
                        "\(action.rawValue) on \(layoutID), type \(keyboardType): key \(code) types no candidate"
                    )
                }
            }
        }
    }

    @Test(arguments: ["com.apple.keylayout.French", "com.apple.keylayout.Czech"])
    func layoutTypingNoBackOrForwardCandidateUsesUSPosition(layoutID: String) throws {
        let layouts = [try layout(layoutID)]
        for keyboardType in [ansiKeyboardType, isoKeyboardType] {
            #expect(KeyboardLayoutResolver.keyCode(for: try shortcut(.back), in: layouts, keyboardType: keyboardType) == 33)
            #expect(KeyboardLayoutResolver.keyCode(for: try shortcut(.forward), in: layouts, keyboardType: keyboardType) == 30)
        }
    }

    @Test func everyBuiltInFallsBackWithoutLayouts() {
        for action in GestureAction.allCases {
            guard let entry = ActionShortcut.shortcut(for: action) else { continue }
            #expect(
                KeyboardLayoutResolver.keyCode(for: entry, in: [], keyboardType: ansiKeyboardType) == entry.fallbackKeyCode,
                "\(action.rawValue) without layouts"
            )
            #expect(
                KeyboardLayoutResolver.keyCode(for: entry, in: [Data() as CFData], keyboardType: ansiKeyboardType) == entry.fallbackKeyCode,
                "\(action.rawValue) with empty layout data"
            )
        }
    }

    @Test func emptyLayoutDataIsSkippedBeforeTheNextLayout() throws {
        let layouts = [Data() as CFData, try layout("com.apple.keylayout.German")]
        #expect(KeyboardLayoutResolver.keyCode(for: try shortcut(.back), in: layouts, keyboardType: ansiKeyboardType) == 41)
        #expect(KeyboardLayoutResolver.keyCode(for: try shortcut(.undo), in: layouts, keyboardType: ansiKeyboardType) == 16)
        #expect(KeyboardLayoutResolver.keyCode(for: try shortcut(.openHelp), in: layouts, keyboardType: ansiKeyboardType) == 27)
    }

    // MARK: - Layout switch at runtime (issue #43)

    @Test func performerResolvesTheLayoutActiveAtEachGesture() async throws {
        let us = try layout("com.apple.keylayout.US")
        let german = try layout("com.apple.keylayout.German")
        var active = [us]
        var sent: [CGKeyCode] = []
        let performer = MacShortcutActionPerformer(postKeystroke: { shortcut in
            MacShortcutActionPerformer.post(shortcut, layouts: active, keyboardType: ansiKeyboardType) { code, _ in
                sent.append(code)
            }
        })
        // Same instance throughout: switching the layout needs no restart.
        performer.perform(.builtIn(.back))
        await Task.yield()
        await Task.yield()
        active = [german]
        performer.perform(.builtIn(.back))
        await Task.yield()
        await Task.yield()
        performer.perform(.builtIn(.undo))
        await Task.yield()
        await Task.yield()
        active = [us]
        performer.perform(.builtIn(.undo))
        await Task.yield()
        await Task.yield()
        #expect(sent == [33, 41, 16, 6])
    }

    @Test func postHandsResolvedKeyAndModifiersToSend() throws {
        let german = try layout("com.apple.keylayout.German")
        var sentCode: CGKeyCode?
        var sentFlags: CGEventFlags?
        MacShortcutActionPerformer.post(try shortcut(.redo), layouts: [german], keyboardType: ansiKeyboardType) { code, flags in
            sentCode = code
            sentFlags = flags
        }
        #expect(sentCode == 16)
        #expect(sentFlags == CGEventFlags([.maskCommand, .maskShift]))
    }
}
