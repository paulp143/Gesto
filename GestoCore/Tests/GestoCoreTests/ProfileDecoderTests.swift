import Foundation
import Testing
@testable import GestoCore

/// Loader for the profile JSON files in `ProfileFixtures/`.
enum ProfileFixtureFiles {
    static func data(_ name: String) throws -> Data {
        guard let directory = Bundle.module.url(forResource: "ProfileFixtures", withExtension: nil) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Data(contentsOf: directory.appendingPathComponent(name))
    }
}

@Suite("ProfileDecoder")
struct ProfileDecoderTests {
    private let reload = CustomAction(
        title: "Reload Window",
        keys: KeyCombination(key: "r", modifiers: [.control, .option, .command])!
    )
    private let toggleSidebar = CustomAction(
        title: "Toggle Sidebar",
        keys: KeyCombination(key: "b", modifiers: [.command])!
    )

    @Test func decodesFullProfile() throws {
        let result = ProfileDecoder.decode(try ProfileFixtureFiles.data("valid_full.json"), source: "valid_full.json")
        #expect(result.errors.isEmpty)
        #expect(result.profile?.templates.actions.isEmpty == true)
        #expect(result.profile == ActionProfile(
            bundleIdentifier: "com.example.editor",
            source: "valid_full.json",
            bindings: ActionBindings([
                Gesture(.down): .builtIn(.undo),
                Gesture(.up, .left): .builtIn(.redo),
                Gesture(.down, .up): .custom(reload),
                Gesture(.right, .down): .custom(toggleSidebar),
            ])
        ))
    }

    @Test func decodesEmptyBindings() throws {
        let result = ProfileDecoder.decode(try ProfileFixtureFiles.data("valid_empty_bindings.json"), source: "e.json")
        #expect(result.errors.isEmpty)
        #expect(result.profile?.bindings == ActionBindings())
    }

    @Test func ignoresUnknownKeys() throws {
        let result = ProfileDecoder.decode(try ProfileFixtureFiles.data("valid_unknown_keys.json"), source: "u.json")
        #expect(result.errors.isEmpty)
        #expect(result.profile?.bindings == ActionBindings([Gesture(.left): .builtIn(.back)]))
    }

    @Test("file-level errors reject the whole file", arguments: [
        ("invalid_json", ProfileLoadError.Reason.invalidJSON),
        ("invalid_not_object", .invalidJSON),
        ("invalid_format_version", .unsupportedFormatVersion),
        ("invalid_format_version_bool", .unsupportedFormatVersion),
        ("invalid_missing_bundle_identifier", .missingBundleIdentifier),
        ("invalid_missing_bindings", .missingBindings),
    ])
    func fileLevelErrors(_ name: String, _ reason: ProfileLoadError.Reason) throws {
        let result = ProfileDecoder.decode(try ProfileFixtureFiles.data("\(name).json"), source: "\(name).json")
        #expect(result.profile == nil)
        #expect(result.errors == [ProfileLoadError(source: "\(name).json", reason: reason)])
    }

    @Test func reportsEveryInvalidEntryAndKeepsValidOnes() throws {
        let result = ProfileDecoder.decode(try ProfileFixtureFiles.data("invalid_entries.json"), source: "invalid_entries.json")
        #expect(result.profile?.bindings == ActionBindings([Gesture(.down): .builtIn(.undo)]))
        let expected: [(Int, ProfileLoadError.Reason)] = [
            (1, .invalidEntry),
            (2, .missingField("gesture")),
            (3, .wrongType(field: "gesture", expected: "an array of direction names")),
            (4, .emptyGesture),
            (5, .unknownDirection("upp")),
            (6, .repeatedDirection(.up)),
            (7, .gestureTooLong(count: 9, maximum: 8)),
            (8, .missingAction),
            (9, .conflictingAction),
            (10, .wrongType(field: "action", expected: "a string")),
            (11, .unknownAction("undoo")),
            (12, .unexpectedTitle),
            (13, .wrongType(field: "shortcut", expected: "an object")),
            (14, .missingField("shortcut.key")),
            (15, .wrongType(field: "shortcut.key", expected: "a string")),
            (16, .unsupportedKey("F5")),
            (17, .missingField("shortcut.modifiers")),
            (18, .wrongType(field: "shortcut.modifiers", expected: "an array of modifier names")),
            (19, .unknownModifier("cmd")),
            (20, .missingCommandModifier),
            (21, .missingTitle),
            (22, .duplicateGesture(gesture: Gesture(.down), firstEntryIndex: 0)),
        ]
        #expect(result.errors.map(\.entryIndex) == expected.map { $0.0 })
        #expect(result.errors.map(\.reason) == expected.map { $0.1 })
        #expect(result.errors.allSatisfy { $0.source == "invalid_entries.json" })
    }

    /// Every built-in action is a valid action name in a profile, so a new `GestureAction`
    /// (e.g. `forward`) needs no decoder change.
    @Test("every built-in action name decodes", arguments: GestureAction.allCases)
    func decodesEveryBuiltInActionName(action: GestureAction) {
        let json = Data("""
        {"formatVersion": 1, "bundleIdentifier": "com.x", "bindings": [
          {"gesture": ["down", "up"], "action": "\(action.rawValue)"}]}
        """.utf8)
        let result = ProfileDecoder.decode(json, source: "t.json")
        #expect(result.errors.isEmpty)
        #expect(result.profile?.bindings.action(for: Gesture(.down, .up)) == .builtIn(action))
    }

    @Test func trimsBundleIdentifierAndTitle() {
        let json = Data("""
        {"formatVersion": 1, "bundleIdentifier": "  com.x  ", "bindings": [
          {"gesture": ["down"], "title": " Reload ", "shortcut": {"key": "r", "modifiers": ["command"]}}]}
        """.utf8)
        let result = ProfileDecoder.decode(json, source: "t.json")
        #expect(result.profile?.bundleIdentifier == "com.x")
        #expect(result.profile?.bindings.action(for: Gesture(.down)) == .custom(CustomAction(
            title: "Reload",
            keys: KeyCombination(key: "r", modifiers: [.command])!
        )))
    }

    @Test func respectsMaximumDirections() {
        let json = Data(#"{"formatVersion": 1, "bundleIdentifier": "x", "bindings": [{"gesture": ["up","left","down"], "action": "undo"}]}"#.utf8)
        let result = ProfileDecoder.decode(json, source: "m.json", maximumDirections: 2)
        #expect(result.errors == [ProfileLoadError(source: "m.json", entryIndex: 0, reason: .gestureTooLong(count: 3, maximum: 2))])
    }

    @Test("custom entries reject bad titles", arguments: [
        ("", ProfileLoadError.Reason.missingTitle),
        (#","title": """#, .missingTitle),
        (#","title": "   ""#, .missingTitle),
        (#","title": null"#, .wrongType(field: "title", expected: "a string")),
        (#","title": 5"#, .wrongType(field: "title", expected: "a string")),
        (#","title": ["Reload"]"#, .wrongType(field: "title", expected: "a string")),
    ])
    func customEntryRejectsBadTitles(_ titleMember: String, _ reason: ProfileLoadError.Reason) {
        let json = Data(
            (#"{"formatVersion": 1, "bundleIdentifier": "x", "bindings": [{"gesture": ["down"], "shortcut": {"key": "r", "modifiers": ["command"]}"# + titleMember + "}]}").utf8
        )
        let result = ProfileDecoder.decode(json, source: "t.json")
        #expect(result.profile?.bindings == ActionBindings())
        #expect(result.errors == [ProfileLoadError(source: "t.json", entryIndex: 0, reason: reason)])
    }

    @Test func decodesSpecialKeyShortcut() throws {
        let json = Data(
            #"{"formatVersion": 1, "bundleIdentifier": "x", "bindings": [{"gesture": ["down"], "title": "Next", "shortcut": {"key": "leftArrow", "modifiers": ["command", "option"]}}]}"#.utf8
        )
        let result = ProfileDecoder.decode(json, source: "t.json")
        let keys = try #require(KeyCombination(special: .leftArrow, modifiers: [.command, .option]))
        #expect(result.errors.isEmpty)
        #expect(result.profile?.bindings.action(for: Gesture(.down)) == .custom(CustomAction(title: "Next", keys: keys)))
    }

    @Test func decodesUnmodifiedEscape() throws {
        let json = Data(
            #"{"formatVersion": 1, "bundleIdentifier": "x", "bindings": [{"gesture": ["down"], "title": "Stop", "shortcut": {"key": "escape", "modifiers": []}}]}"#.utf8
        )
        let result = ProfileDecoder.decode(json, source: "t.json")
        let keys = try #require(KeyCombination(special: .escape, modifiers: []))
        #expect(result.errors.isEmpty)
        #expect(result.profile?.bindings.action(for: Gesture(.down)) == .custom(CustomAction(title: "Stop", keys: keys)))
    }

    @Test func unmodifiedSpaceIsMissingCommandModifier() {
        let json = Data(
            #"{"formatVersion": 1, "bundleIdentifier": "x", "bindings": [{"gesture": ["down"], "title": "Space", "shortcut": {"key": "space", "modifiers": ["shift"]}}]}"#.utf8
        )
        let result = ProfileDecoder.decode(json, source: "t.json")
        #expect(result.profile?.bindings == ActionBindings())
        #expect(result.errors == [ProfileLoadError(source: "t.json", entryIndex: 0, reason: .missingCommandModifier)])
    }

    @Test func unknownKeyNameIsUnsupportedKey() {
        let json = Data(
            #"{"formatVersion": 1, "bundleIdentifier": "x", "bindings": [{"gesture": ["down"], "title": "Enter", "shortcut": {"key": "Return", "modifiers": ["command"]}}]}"#.utf8
        )
        let result = ProfileDecoder.decode(json, source: "t.json")
        #expect(result.profile?.bindings == ActionBindings())
        #expect(result.errors == [ProfileLoadError(source: "t.json", entryIndex: 0, reason: .unsupportedKey("Return"))])
    }

    @Test func emptyDataIsInvalidJSON() {
        let result = ProfileDecoder.decode(Data(), source: "empty.json")
        #expect(result.profile == nil)
        #expect(result.errors == [ProfileLoadError(source: "empty.json", reason: .invalidJSON)])
    }

    @Test func decodesDisabledEntryAsTemplate() throws {
        let json = Data("""
        {"formatVersion": 1, "bundleIdentifier": "com.x", "bindings": [
          {"gesture": ["left", "down"], "title": "Close All Tabs", "shortcut": {"key": "w", "modifiers": ["option", "command"]}, "enabled": false}
        ]}
        """.utf8)
        let result = ProfileDecoder.decode(json, source: "t.json")
        #expect(result.errors.isEmpty)
        let gesture = Gesture(.left, .down)
        #expect(result.profile?.bindings.action(for: gesture) == nil)
        let keys = try #require(KeyCombination(key: "w", modifiers: [.option, .command]))
        #expect(result.profile?.templates.action(for: gesture) == .custom(CustomAction(title: "Close All Tabs", keys: keys)))
    }

    @Test func enabledTrueAndMissingAreActive() {
        let json = Data("""
        {"formatVersion": 1, "bundleIdentifier": "com.x", "bindings": [
          {"gesture": ["down"], "action": "undo", "enabled": true},
          {"gesture": ["up"], "action": "redo"}
        ]}
        """.utf8)
        let result = ProfileDecoder.decode(json, source: "t.json")
        #expect(result.errors.isEmpty)
        #expect(result.profile?.bindings.action(for: Gesture(.down)) == .builtIn(.undo))
        #expect(result.profile?.bindings.action(for: Gesture(.up)) == .builtIn(.redo))
        #expect(result.profile?.templates.actions.isEmpty == true)
    }

    @Test("non-boolean enabled is wrongType", arguments: [
        "\"no\"",
        "1",
        "null",
        "[]",
    ])
    func nonBooleanEnabledIsWrongType(_ value: String) {
        let json = Data("""
        {"formatVersion": 1, "bundleIdentifier": "com.x", "bindings": [
          {"gesture": ["down"], "action": "undo", "enabled": \(value)},
          {"gesture": ["up"], "action": "redo"}
        ]}
        """.utf8)
        let result = ProfileDecoder.decode(json, source: "t.json")
        #expect(result.errors == [ProfileLoadError(
            source: "t.json",
            entryIndex: 0,
            reason: .wrongType(field: "enabled", expected: "a boolean")
        )])
        #expect(result.profile?.bindings == ActionBindings([Gesture(.up): .builtIn(.redo)]))
        #expect(result.profile?.templates.actions.isEmpty == true)
    }

    @Test func templateAndActiveOnSameGestureIsDuplicate() {
        let json = Data("""
        {"formatVersion": 1, "bundleIdentifier": "com.x", "bindings": [
          {"gesture": ["down"], "action": "undo", "enabled": false},
          {"gesture": ["down"], "action": "redo"}
        ]}
        """.utf8)
        let result = ProfileDecoder.decode(json, source: "t.json")
        #expect(result.errors == [ProfileLoadError(
            source: "t.json",
            entryIndex: 1,
            reason: .duplicateGesture(gesture: Gesture(.down), firstEntryIndex: 0)
        )])
        #expect(result.profile?.templates == ActionBindings([Gesture(.down): .builtIn(.undo)]))
        #expect(result.profile?.bindings.actions.isEmpty == true)
    }
}
