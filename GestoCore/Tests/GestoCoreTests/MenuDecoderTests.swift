import Foundation
import Testing
@testable import GestoCore

/// Loader for the menu JSON files in `MenuFixtures/`.
enum MenuFixtureFiles {
    static func data(_ name: String) throws -> Data {
        guard let directory = Bundle.module.url(forResource: "MenuFixtures", withExtension: nil) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Data(contentsOf: directory.appendingPathComponent(name))
    }
}

@Suite("MenuDecoder")
struct MenuDecoderTests {
    private static let source = "menu.json"

    private func decode(_ json: String) -> MenuDecodingResult {
        MenuDecoder.decode(Data(json.utf8), source: Self.source)
    }

    private func fixture(_ name: String) throws -> MenuDecodingResult {
        MenuDecoder.decode(try MenuFixtureFiles.data(name), source: name)
    }

    /// Wraps entries into a valid file: `{"formatVersion": 1, "slots": [<entries>]}`.
    private func decode(entries: String) -> MenuDecodingResult {
        decode(#"{"formatVersion": 1, "slots": [\#(entries)]}"#)
    }

    private func error(_ path: [Int]?, _ reason: MenuLoadError.Reason) -> MenuLoadError {
        MenuLoadError(source: Self.source, entryPath: path, reason: reason)
    }

    private func copy() throws -> CustomAction {
        CustomAction(title: "Copy", keys: try #require(KeyCombination(key: "c", modifiers: [.command])))
    }

    // MARK: - Valid files

    @Test func decodesTheFullLayout() throws {
        let result = try fixture("valid_full.json")
        #expect(result.errors.isEmpty)
        let layout = try #require(result.layout)
        #expect(layout.root.occupiedCount == 4)
        #expect(layout.root[.upRight] == nil)
        guard case .submenu(let file)? = layout.root[.up], case .submenu(let edit)? = layout.root[.right],
              case .submenu(let view)? = layout.root[.down], case .submenu(let system)? = layout.root[.left] else {
            Issue.record("root up, right, down and left must be submenus")
            return
        }
        #expect([file.title, edit.title, view.title, system.title] == ["File", "Edit", "View", "System"])
        #expect(file.entries.occupiedCount == 2)
        #expect(edit.entries.occupiedCount == 7)
        #expect(view.entries.occupiedCount == 1)
        #expect(system.entries.occupiedCount == 6)
        #expect(edit.entries[.upLeft] == MenuEntry(action: .bound(.builtIn(.undo)), title: "Undo"))
        #expect(system.entries[.right] == MenuEntry(action: .system(.missionControl), title: "Mission Control"))
    }

    @Test func gapsAreAllowed() throws {
        let result = try fixture("valid_gaps.json")
        #expect(result.errors.isEmpty)
        let layout = try #require(result.layout)
        #expect(layout.root.occupiedCount == 3)
        #expect(MenuDirection.allCases.filter { layout.root[$0] == nil }.count == 5)
        #expect(layout.root[.up] == .entry(MenuEntry(action: .bound(.builtIn(.undo)), title: nil)))
        let copied = try copy()
        #expect(layout.root[.right] == .entry(MenuEntry(action: .bound(.custom(copied)), title: "Copy")))
        #expect(layout.root[.left] == .entry(MenuEntry(action: .system(.volumeUp), title: nil)))
    }

    @Test func ninthEntryIsReportedAsDuplicateAndTheFirstEightStay() throws {
        let result = try fixture("too_many_slots.json")
        let layout = try #require(result.layout)
        #expect(layout.root.occupiedCount == 8)
        #expect(result.errors == [
            MenuLoadError(source: "too_many_slots.json", entryPath: [8], reason: .duplicateDirection(.up, firstEntryIndex: 0)),
        ])
    }

    @Test func firstEntryWinsForADuplicateDirection() throws {
        let result = decode(entries: #"{"direction": "up", "action": "undo"}, {"direction": "up", "action": "redo"}"#)
        let layout = try #require(result.layout)
        #expect(layout.root[.up] == .entry(MenuEntry(action: .bound(.builtIn(.undo)), title: nil)))
        #expect(result.errors == [error([1], .duplicateDirection(.up, firstEntryIndex: 0))])
    }

    @Test func rejectedEntryDoesNotReserveItsDirection() throws {
        let result = decode(entries: #"{"direction": "up", "action": "nope"}, {"direction": "up", "action": "redo"}"#)
        let layout = try #require(result.layout)
        #expect(layout.root[.up] == .entry(MenuEntry(action: .bound(.builtIn(.redo)), title: nil)))
        #expect(result.errors == [error([0], .unknownAction("nope"))])
    }

    // MARK: - Entry errors

    @Test func reportsEveryEntryProblemWithItsPath() throws {
        let result = try fixture("invalid_entries.json")
        let layout = try #require(result.layout)
        #expect(layout.root.occupiedCount == 1)
        #expect(layout.root[.up] == .entry(MenuEntry(action: .bound(.builtIn(.undo)), title: nil)))
        let name = "invalid_entries.json"
        func e(_ index: Int, _ reason: MenuLoadError.Reason) -> MenuLoadError {
            MenuLoadError(source: name, entryPath: [index], reason: reason)
        }
        #expect(result.errors == [
            e(1, .invalidEntry),
            e(2, .missingField("direction")),
            e(3, .wrongType(field: "direction", expected: "a string")),
            e(4, .unknownDirection("upp")),
            e(5, .missingAction),
            e(6, .conflictingAction),
            e(7, .unknownAction("undoo")),
            e(8, .actionNotAllowed("openAppMenu")),
            e(9, .missingTitle),
            e(10, .invalidShortcut(.unsupportedKey("F5"))),
            e(11, .wrongType(field: "title", expected: "a string")),
            e(12, .duplicateDirection(.up, firstEntryIndex: 0)),
        ])
    }

    @Test(arguments: [
        (#"{"direction": "up", "action": "undo", "shortcut": {"key": "c", "modifiers": ["command"]}}"#, MenuLoadError.Reason.conflictingAction),
        (#"{"direction": "up", "action": "undo", "submenu": []}"#, .conflictingAction),
        (#"{"direction": "up", "title": "X"}"#, .missingAction),
        (#"{"direction": "up", "shortcut": {"key": "c", "modifiers": ["command"]}}"#, .missingTitle),
        (#"{"direction": "up", "title": "  ", "shortcut": {"key": "c", "modifiers": ["command"]}}"#, .missingTitle),
        (#"{"direction": "up", "title": 3, "shortcut": {"key": "c", "modifiers": ["command"]}}"#, .wrongType(field: "title", expected: "a string")),
        (#"{"direction": "up", "title": "X", "shortcut": {"key": "F5", "modifiers": ["command"]}}"#, .invalidShortcut(.unsupportedKey("F5"))),
        (#"{"direction": "up", "title": "X", "shortcut": {"key": "c", "modifiers": ["shift"]}}"#, .invalidShortcut(.missingCommandModifier)),
        (#"{"direction": "up", "title": "X", "shortcut": {"key": "c", "modifiers": ["cmd"]}}"#, .invalidShortcut(.unknownModifier("cmd"))),
        (#"{"direction": "up", "title": "X", "shortcut": 5}"#, .invalidShortcut(.wrongType(field: "shortcut", expected: "an object"))),
        (#"{"direction": "up", "action": 5}"#, .wrongType(field: "action", expected: "a string")),
        (#"{"direction": "up", "action": "openAppMenu"}"#, .actionNotAllowed("openAppMenu")),
        (#"{"direction": "up", "action": "undo", "title": ""}"#, .missingTitle),
        (#"{"direction": "up", "submenu": [{"direction": "up", "action": "undo"}]}"#, .missingTitle),
        (#"{"direction": "up", "title": "S", "submenu": {"direction": "up"}}"#, .wrongType(field: "submenu", expected: "an array of entries")),
        (#"{"direction": "up", "title": "S", "submenu": []}"#, .emptySubmenu),
        (#"{"direction": 1, "action": "undo"}"#, .wrongType(field: "direction", expected: "a string")),
        (#"{"action": "undo"}"#, .missingField("direction")),
        (#"{"direction": "Up", "action": "undo"}"#, .unknownDirection("Up")),
        (#"[1]"#, .invalidEntry),
    ] as [(String, MenuLoadError.Reason)])
    func entryReasons(entry: String, reason: MenuLoadError.Reason) throws {
        // A second valid entry keeps the file itself valid.
        let result = decode(entries: entry + #", {"direction": "down", "action": "redo"}"#)
        #expect(result.errors == [error([0], reason)])
        let layout = try #require(result.layout)
        #expect(layout.root.occupiedCount == 1)
    }

    @Test func namedActionKeepsItsTitleOrHasNone() throws {
        let result = decode(entries: #"""
        {"direction": "up", "action": "undo", "title": "  Take back  "},
        {"direction": "down", "action": "redo"}
        """#)
        let layout = try #require(result.layout)
        #expect(layout.root[.up] == .entry(MenuEntry(action: .bound(.builtIn(.undo)), title: "Take back")))
        #expect(layout.root[.down] == .entry(MenuEntry(action: .bound(.builtIn(.redo)), title: nil)))
    }

    @Test(arguments: GestureAction.allCases.filter { $0 != .openAppMenu })
    func everyBuiltInActionDecodes(action: GestureAction) throws {
        let result = decode(entries: #"{"direction": "up", "action": "\#(action.rawValue)"}"#)
        #expect(result.errors.isEmpty)
        let layout = try #require(result.layout)
        #expect(layout.root[.up] == .entry(MenuEntry(action: .bound(.builtIn(action)), title: nil)))
    }

    @Test(arguments: SystemFunction.allCases)
    func everySystemFunctionDecodes(function: SystemFunction) throws {
        let result = decode(entries: #"{"direction": "up", "action": "\#(function.rawValue)"}"#)
        #expect(result.errors.isEmpty)
        let layout = try #require(result.layout)
        #expect(layout.root[.up] == .entry(MenuEntry(action: .system(function), title: nil)))
    }

    @Test func customShortcutUsesTrimmedTitle() throws {
        let result = decode(entries: #"{"direction": "up", "title": " Copy ", "shortcut": {"key": "c", "modifiers": ["command"]}}"#)
        #expect(result.errors.isEmpty)
        let layout = try #require(result.layout)
        let copied = try copy()
        #expect(layout.root[.up] == .entry(MenuEntry(action: .bound(.custom(copied)), title: "Copy")))
    }

    // MARK: - Submenus

    @Test func nestedSubmenuIsRejectedAtItsPath() throws {
        let result = try fixture("nested_submenu.json")
        let layout = try #require(result.layout)
        #expect(result.errors == [
            MenuLoadError(source: "nested_submenu.json", entryPath: [0, 1], reason: .nestedSubmenu),
        ])
        guard case .submenu(let outer)? = layout.root[.up] else {
            Issue.record("root up must be a submenu")
            return
        }
        #expect(outer.entries.occupiedCount == 1)
        #expect(outer.entries[.up] == MenuEntry(action: .bound(.builtIn(.undo)), title: nil))
    }

    @Test func submenuWithOnlyInvalidEntriesReportsInnerErrorsThenEmptySubmenu() throws {
        let result = decode(entries: #"""
        {"direction": "up", "title": "S", "submenu": [{"direction": "up", "action": "nope"}, "text"]},
        {"direction": "down", "action": "redo"}
        """#)
        #expect(result.errors == [
            error([0, 0], .unknownAction("nope")),
            error([0, 1], .invalidEntry),
            error([0], .emptySubmenu),
        ])
        let layout = try #require(result.layout)
        #expect(layout.root[.up] == nil)
        #expect(layout.root.occupiedCount == 1)
    }

    @Test func duplicateDirectionInsideASubmenuIsReported() throws {
        let result = decode(entries: #"""
        {"direction": "up", "title": "S", "submenu": [
          {"direction": "left", "action": "undo"}, {"direction": "left", "action": "redo"}]}
        """#)
        #expect(result.errors == [error([0, 1], .duplicateDirection(.left, firstEntryIndex: 0))])
    }

    // MARK: - File level

    @Test(arguments: [
        ("invalid_json.json", MenuLoadError.Reason.invalidJSON),
        ("invalid_format_version.json", .unsupportedFormatVersion),
        ("invalid_missing_slots.json", .missingSlots),
    ] as [(String, MenuLoadError.Reason)])
    func fileLevelErrorsRejectTheWholeFile(name: String, reason: MenuLoadError.Reason) throws {
        let result = try fixture(name)
        #expect(result.layout == nil)
        #expect(result.errors == [MenuLoadError(source: name, reason: reason)])
        #expect(result.errors.allSatisfy { $0.isFatal })
    }

    @Test func allEntriesInvalidGivesNoValidSlots() throws {
        let result = try fixture("invalid_all_entries.json")
        #expect(result.layout == nil)
        #expect(result.errors == [
            MenuLoadError(source: "invalid_all_entries.json", entryPath: [0], reason: .invalidEntry),
            MenuLoadError(source: "invalid_all_entries.json", entryPath: [1], reason: .missingAction),
            MenuLoadError(source: "invalid_all_entries.json", reason: .noValidSlots),
        ])
    }

    @Test func emptySlotsArrayGivesNoValidSlots() {
        let result = decode(entries: "")
        #expect(result.layout == nil)
        #expect(result.errors == [error(nil, .noValidSlots)])
    }

    @Test(arguments: [
        "[]",
        "5",
        #"{"slots": []}"#,
        #"{"formatVersion": 2, "slots": []}"#,
        #"{"formatVersion": true, "slots": []}"#,
        #"{"formatVersion": "1", "slots": []}"#,
    ])
    func invalidTopLevelIsRejected(json: String) {
        let result = decode(json)
        #expect(result.layout == nil)
        #expect(result.errors.count == 1)
        #expect(result.errors.allSatisfy { $0.isFatal })
    }

    @Test(arguments: [#"{"formatVersion": 1}"#, #"{"formatVersion": 1, "slots": {}}"#, #"{"formatVersion": 1, "slots": "x"}"#])
    func missingOrWrongSlotsIsRejected(json: String) {
        #expect(decode(json).errors == [error(nil, .missingSlots)])
    }

    @Test func unknownTopLevelKeysAreIgnored() throws {
        let result = decode(#"{"formatVersion": 1, "comment": "x", "slots": [{"direction": "up", "action": "undo"}]}"#)
        #expect(result.errors.isEmpty)
        let layout = try #require(result.layout)
        #expect(layout.root.occupiedCount == 1)
    }

    @Test func unreadableTopLevelDoesNotCrashOnEmptyData() {
        let result = MenuDecoder.decode(Data(), source: "menu.json")
        #expect(result.layout == nil)
        #expect(result.errors == [error(nil, .invalidJSON)])
    }
}
