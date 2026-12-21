import Foundation
import Testing
@testable import GestoCore

/// Decoding of the optional `menu` section of a profile (issue #319). The section never rejects the file.
@Suite("Function menu decoding")
struct FunctionMenuDecodingTests {
    private func decode(_ json: String) -> ProfileDecodingResult {
        ProfileDecoder.decode(Data(json.utf8), source: "t.json")
    }

    /// A profile with one binding and the given raw `menu` value, or no `menu` key for `nil`.
    private func profile(menu: String?) -> String {
        let key = menu.map { ",\n  \"menu\": \($0)" } ?? ""
        return """
        {
          "formatVersion": 1,
          "bundleIdentifier": "com.example.menu",
          "bindings": [
            { "gesture": ["left", "up"], "title": "Reply", "shortcut": { "key": "r", "modifiers": ["command"] } }
          ]\(key)
        }
        """
    }

    private let newMessage = "{ \"title\": \"New Message\", \"icon\": \"square.and.pencil\", \"shortcut\": { \"key\": \"n\", \"modifiers\": [\"command\"] } }"

    @Test func absentMenuIsNil() {
        let result = decode(profile(menu: nil))
        #expect(result.profile?.menu == nil)
        #expect(result.errors.isEmpty)
    }

    @Test func nullMenuIsNil() {
        let result = decode(profile(menu: "null"))
        #expect(result.profile?.menu == nil)
        #expect(result.errors.isEmpty)
    }

    @Test func nonArrayMenuIsNilWithNonFatalError() {
        let result = decode(profile(menu: "{}"))
        #expect(result.profile != nil)
        #expect(result.profile?.menu == nil)
        #expect(result.errors.count == 1)
        #expect(result.errors.first?.section == .menu)
        #expect(result.errors.first?.isFatal == false)
    }

    @Test func emptyArrayIsEmptyMenu() {
        let result = decode(profile(menu: "[]"))
        #expect(result.profile?.menu == [])
        #expect(result.errors.isEmpty)
    }

    @Test func validEntriesKeepOrder() throws {
        let result = ProfileDecoder.decode(try ProfileFixtureFiles.data("valid_menu.json"), source: "valid_menu.json")
        #expect(result.errors.isEmpty)
        let menu = try #require(result.profile?.menu)
        #expect(menu.map(\.title) == ["New Message", "Archive"])
        #expect(menu.map(\.icon) == ["square.and.pencil", nil])
        #expect(menu[0].keys == KeyCombination(key: "n", modifiers: [.command]))
    }

    @Test func iconIsTrimmedAndEmptyIconIsNil() {
        let result = decode(profile(menu: """
        [
          { "title": "A", "icon": " star ", "shortcut": { "key": "a", "modifiers": ["command"] } },
          { "title": "B", "icon": "  ", "shortcut": { "key": "b", "modifiers": ["command"] } }
        ]
        """))
        #expect(result.profile?.menu?.map(\.icon) == ["star", nil])
    }

    @Test func nonStringIconRejectsEntry() {
        let result = decode(profile(menu: "[{ \"title\": \"A\", \"icon\": 3, \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }]"))
        // Only invalid entries: the menu counts as missing, so the bindings fallback applies (issue #324).
        #expect(result.profile?.menu == nil)
        #expect(result.errors.first?.entryIndex == 0)
        #expect(result.errors.first?.reason == .wrongType(field: "icon", expected: "a string"))
    }

    @Test func missingTitleRejectsEntry() {
        let result = decode(profile(menu: "[{ \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }]"))
        #expect(result.errors.first?.reason == .missingField("title"))
    }

    @Test func blankTitleRejectsEntry() {
        let result = decode(profile(menu: "[{ \"title\": \"   \", \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }]"))
        #expect(result.errors.first?.reason == .missingTitle)
    }

    @Test func nonStringTitleRejectsEntry() {
        let result = decode(profile(menu: "[{ \"title\": 1, \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }]"))
        #expect(result.errors.first?.reason == .wrongType(field: "title", expected: "a string"))
    }

    @Test func nonObjectEntryIsInvalid() {
        let result = decode(profile(menu: "[\"x\"]"))
        #expect(result.errors.first?.reason == .invalidEntry)
        #expect(result.errors.first?.entryIndex == 0)
        #expect(result.errors.first?.section == .menu)
    }

    @Test func missingShortcutRejectsEntry() {
        let result = decode(profile(menu: "[{ \"title\": \"A\" }]"))
        #expect(result.errors.first?.reason == .missingField("shortcut"))
    }

    @Test func nonObjectShortcutRejectsEntry() {
        let result = decode(profile(menu: "[{ \"title\": \"A\", \"shortcut\": \"cmd+n\" }]"))
        #expect(result.errors.first?.reason == .wrongType(field: "shortcut", expected: "an object"))
    }

    @Test func shortcutErrorsUseShortcutReasons() {
        let unsupported = decode(profile(menu: "[{ \"title\": \"A\", \"shortcut\": { \"key\": \"f13\", \"modifiers\": [\"command\"] } }]"))
        #expect(unsupported.errors.first?.reason == .unsupportedKey("f13"))
        let unknownModifier = decode(profile(menu: "[{ \"title\": \"A\", \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"hyper\"] } }]"))
        #expect(unknownModifier.errors.first?.reason == .unknownModifier("hyper"))
        let noCommand = decode(profile(menu: "[{ \"title\": \"A\", \"shortcut\": { \"key\": \"a\", \"modifiers\": [] } }]"))
        #expect(noCommand.errors.first?.reason == .missingCommandModifier)
    }

    @Test func unknownEntryKeysAreIgnored() {
        let result = decode(profile(menu: "[{ \"title\": \"A\", \"comment\": \"x\", \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }]"))
        #expect(result.errors.isEmpty)
        #expect(result.profile?.menu?.map(\.title) == ["A"])
    }

    @Test func moreThanTwentyEntriesReportOnceAndCap() {
        let entries = (0..<22).map { "{ \"title\": \"E\($0)\", \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }" }
        let result = decode(profile(menu: "[\(entries.joined(separator: ","))]"))
        #expect(result.profile?.menu?.count == FunctionMenuEntry.maximumCount)
        let tooMany = result.errors.filter { $0.reason == .tooManyMenuEntries(maximum: 20) }
        #expect(tooMany.count == 1)
        #expect(tooMany.first?.entryIndex == 20)
        #expect(result.errors.count == 1)
    }

    @Test func menuDoesNotChangeBindings() {
        let without = decode(profile(menu: nil)).profile
        let with = decode(profile(menu: "[\(newMessage)]")).profile
        #expect(with?.bindings == without?.bindings)
        #expect(with?.templates == without?.templates)
        #expect(with?.unbound == without?.unbound)
    }

    @Test func menuErrorsFollowBindingErrors() {
        let json = """
        {
          "formatVersion": 1,
          "bundleIdentifier": "com.example.menu",
          "bindings": [ { "gesture": [], "title": "Bad", "shortcut": { "key": "r", "modifiers": ["command"] } } ],
          "menu": [ { "shortcut": { "key": "a", "modifiers": ["command"] } } ]
        }
        """
        let result = decode(json)
        #expect(result.errors.count == 2)
        #expect(result.errors.map(\.section) == [.bindings, .menu])
    }

    @Test func duplicateMenuEntriesAreKept() {
        let result = decode(profile(menu: "[\(newMessage), \(newMessage)]"))
        #expect(result.errors.isEmpty)
        #expect(result.profile?.menu?.count == 2)
    }

    @Test func fatalFileErrorSkipsMenu() {
        let json = """
        {
          "formatVersion": 1,
          "bundleIdentifier": "com.example.menu",
          "menu": [ \(newMessage) ]
        }
        """
        let result = decode(json)
        #expect(result.profile == nil)
        #expect(result.errors == [ProfileLoadError(source: "t.json", reason: .missingBindings)])
    }

    @Test func allEntriesInvalidFallsBackToNilMenu() {
        // A typo in every shortcut must not switch the menu off silently (issue #324).
        let result = decode(profile(menu: "[{ \"title\": \"A\", \"shortcut\": { \"key\": \"f13\", \"modifiers\": [\"command\"] } }]"))
        #expect(result.profile?.menu == nil)
        #expect(result.errors.count == 1)
    }

    @Test func titleIsCappedAtMaximumLength() {
        let long = String(repeating: "W", count: 150)
        let result = decode(profile(menu: "[{ \"title\": \"\(long)\", \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }]"))
        #expect(result.profile?.menu?.first?.title.count == FunctionMenuEntry.maximumTitleLength)
    }

    @Test func controlAndFormatCharactersAreRemovedFromTitle() {
        // NUL and a bidi override (U+202E) are removed; a tab becomes a space, so words stay apart.
        let result = decode(profile(menu: "[{ \"title\": \"A\\u0000B\\u202EC\\tD\", \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }]"))
        #expect(result.profile?.menu?.first?.title == "ABC D")
    }

    @Test func zeroWidthJoinerInEmojiSequenceIsKept() {
        // A family emoji is joined with U+200D; removing it would split the sequence.
        let family = "👨\u{200D}👩\u{200D}👧"
        let result = decode(profile(menu: "[{ \"title\": \"\(family)\", \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }]"))
        #expect(result.profile?.menu?.first?.title.unicodeScalars.contains("\u{200D}") == true)
    }

    @Test func iconWithNonASCIILettersIsDropped() {
        let result = decode(profile(menu: "[{ \"title\": \"A\", \"icon\": \"é.star\", \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }]"))
        #expect(result.profile?.menu?.first?.icon == nil)
    }

    @Test func iconWithSpacesIsDropped() {
        let result = decode(profile(menu: "[{ \"title\": \"A\", \"icon\": \"my icon\", \"shortcut\": { \"key\": \"a\", \"modifiers\": [\"command\"] } }]"))
        #expect(result.profile?.menu?.first?.icon == nil)
        #expect(result.errors.isEmpty)
    }
}
