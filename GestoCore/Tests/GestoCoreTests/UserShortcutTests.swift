import Foundation
import Testing
@testable import GestoCore

@Suite("User shortcuts")
struct UserShortcutTests {
    @Test("init? rejects empty or whitespace-only id and title")
    func rejectsEmptyOrWhitespace() {
        let validKeys = KeyCombination(key: "r", modifiers: [.command])!
        #expect(UserShortcut(id: "", title: "Reload", keys: validKeys) == nil)
        #expect(UserShortcut(id: "   ", title: "Reload", keys: validKeys) == nil)
        #expect(UserShortcut(id: "A", title: "", keys: validKeys) == nil)
        #expect(UserShortcut(id: "A", title: "   \n\t ", keys: validKeys) == nil)
    }

    @Test("Title is trimmed of leading and trailing whitespace and newlines")
    func titleIsTrimmed() {
        let validKeys = KeyCombination(key: "r", modifiers: [.command])!
        let shortcut = UserShortcut(id: " A ", title: "  Neu laden \n", keys: validKeys)
        #expect(shortcut != nil)
        #expect(shortcut?.id == "A")
        #expect(shortcut?.title == "Neu laden")
    }

    @Test("ShortcutModifiers.names orders modifiers in knownNames order, empty returns empty")
    func shortcutModifiersNames() {
        let modifiers: ShortcutModifiers = [.control, .command]
        #expect(modifiers.names == ["command", "control"])

        let empty: ShortcutModifiers = []
        #expect(empty.names.isEmpty)
    }

    @Test("Special key shortcut round-trips through stored settings")
    func specialKeyShortcutRoundTripsThroughSettings() throws {
        let keys = try #require(KeyCombination(special: .rightArrow, modifiers: [.command, .option]))
        let shortcut = try #require(UserShortcut(id: "s1", title: "Tab rechts", keys: keys))
        let settings = GestoSettings(userShortcuts: [shortcut])
        let decoded = GestoSettings.decoded(from: try settings.encodedData())
        #expect(decoded.userShortcuts == [shortcut])
    }

    @Test("Stored character shortcut from issue #75 still loads")
    func storedCharacterShortcutFromIssue75StillLoads() throws {
        let json = #"{"userShortcuts":[{"id":"s1","title":"A","shortcut":{"key":"r","modifiers":["command","shift"]}}]}"#
        let decoded = GestoSettings.decoded(from: Data(json.utf8))
        let shortcut = try #require(decoded.userShortcuts.first)
        #expect(shortcut.keys == KeyCombination(key: "r", modifiers: [.command, .shift]))
    }

    @Test("Stored shortcut with an unknown key name is dropped")
    func storedUnknownKeyNameIsDropped() {
        let json = #"{"userShortcuts":[{"id":"s1","title":"A","shortcut":{"key":"F5","modifiers":["command"]}}]}"#
        let decoded = GestoSettings.decoded(from: Data(json.utf8))
        #expect(decoded.userShortcuts.isEmpty)
    }

    @Test("Round-trip EncodedUserShortcut -> JSON -> LossyUserShortcut")
    func roundTrip() throws {
        let keys = KeyCombination(key: "r", modifiers: [.command, .shift])!
        let userShortcut = UserShortcut(id: "sc-1", title: "Reload Page", keys: keys)!
        let encoded = EncodedUserShortcut(userShortcut)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(encoded)

        let decoded = try JSONDecoder().decode(LossyUserShortcut.self, from: data)
        #expect(decoded.shortcut == userShortcut)
    }

    @Test("Exact JSON string representation with sortedKeys")
    func exactJSONString() throws {
        let keys = KeyCombination(key: "r", modifiers: [.command, .shift])!
        let userShortcut = UserShortcut(id: "A", title: "Neu laden", keys: keys)!
        let encoded = EncodedUserShortcut(userShortcut)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(encoded)
        let jsonString = String(data: data, encoding: .utf8)
        #expect(jsonString == #"{"id":"A","shortcut":{"key":"r","modifiers":["command","shift"]},"title":"Neu laden"}"#)
    }

    @Test("Control characters in id or title return nil")
    func controlCharactersRejected() throws {
        let keys = KeyCombination(key: "r", modifiers: [.command])!
        #expect(UserShortcut(id: "a\nb", title: "Reload", keys: keys) == nil)
        #expect(UserShortcut(id: "a", title: "Reload\u{001B}", keys: keys) == nil)
        #expect(UserShortcut(id: "a\0b", title: "Reload", keys: keys) == nil)
    }

    @Test("Invalid payloads decode to nil")
    func invalidPayloadsDecodeToNil() {
        let invalidCases = [
            #"{"id":"A","title":"T","shortcut":{"key":"rr","modifiers":["command"]}}"#,
            #"{"id":"A","title":"T","shortcut":{"key":"ä","modifiers":["command"]}}"#,
            #"{"id":"A","title":"T","shortcut":{"key":"r","modifiers":["shift"]}}"#,
            #"{"id":"A","title":"T","shortcut":{"key":"r","modifiers":["command","super"]}}"#,
            #"{"id":"A","title":"T"}"#,
            #"{"id":"A","title":123,"shortcut":{"key":"r","modifiers":["command"]}}"#,
            #""not-an-object""#
        ]

        for json in invalidCases {
            let data = json.data(using: .utf8)!
            let decoded = try? JSONDecoder().decode(LossyUserShortcut.self, from: data)
            #expect(decoded?.shortcut == nil, "Expected nil for \(json)")
        }
    }

    @Test("customAction preserves title and keys")
    func customActionPreservesTitleAndKeys() {
        let keys = KeyCombination(key: "r", modifiers: [.command])!
        let shortcut = UserShortcut(id: "A", title: "Reload", keys: keys)!
        let action = shortcut.customAction
        #expect(action.title == "Reload")
        #expect(action.keys == keys)
    }

    @Test("customAction carries the shortcut id for usage statistics")
    func customActionCarriesID() {
        let keys = KeyCombination(key: "r", modifiers: [.command])!
        let shortcut = UserShortcut(id: "A", title: "Reload", keys: keys)!
        #expect(shortcut.customAction.userShortcutID == "A")
    }
}
