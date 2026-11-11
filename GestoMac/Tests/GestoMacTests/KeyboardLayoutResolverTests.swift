import Carbon.HIToolbox
import CoreGraphics
import Foundation
import GestoCore
import Testing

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

    @Test func currentLayoutsIsNotEmpty() {
        #expect(!KeyboardLayoutResolver.currentLayouts().isEmpty)
    }
}
