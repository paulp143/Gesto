import Testing
@testable import GestoCore

@Suite("MenuLoadError")
struct MenuLoadErrorTests {
    private static let knownDirections = "up, upRight, right, downRight, down, downLeft, left, upLeft"
    private static let knownActions = "back, forward, undo, redo, closeWindow, openSettings, "
        + "volumeUp, volumeDown, toggleMute, brightnessUp, brightnessDown, missionControl"

    @Test("reason texts", arguments: [
        (MenuLoadError.Reason.unreadableFile, "file could not be read"),
        (.invalidJSON, "not valid JSON or the top level is not an object"),
        (.unsupportedFormatVersion, "formatVersion must be 1"),
        (.missingSlots, "slots is missing or not an array"),
        (.noValidSlots, "no valid slot; the file is ignored"),
        (.invalidEntry, "entry is not a JSON object"),
        (.missingField("direction"), "direction is missing"),
        (.wrongType(field: "title", expected: "a string"), "title must be a string"),
        (.unknownDirection("upp"), "unknown direction \"upp\" (known: \(knownDirections))"),
        (.duplicateDirection(.up, firstEntryIndex: 2), "direction \"up\" is already used by entry 2"),
        (.missingAction, "entry needs one of action, shortcut or submenu"),
        (.conflictingAction, "entry has more than one of action, shortcut and submenu; use one"),
        (.unknownAction("undoo"), "unknown action \"undoo\" (known: \(knownActions))"),
        (.actionNotAllowed("openAppMenu"), "action \"openAppMenu\" is not allowed in the menu"),
        (.missingTitle, "a shortcut or submenu needs a non-empty title"),
        (.invalidShortcut(.missingCommandModifier), "shortcut needs command or control"),
        (.invalidShortcut(.unknownModifier("cmd")), "unknown modifier \"cmd\" (known: command, shift, option, control)"),
        (.nestedSubmenu, "submenus cannot be nested"),
        (.emptySubmenu, "submenu has no valid entries"),
    ] as [(MenuLoadError.Reason, String)])
    func reasonText(_ reason: MenuLoadError.Reason, _ text: String) {
        #expect(reason.description == text)
    }

    @Test func fileLevelFormat() {
        let error = MenuLoadError(source: "menu.json", reason: .invalidJSON)
        #expect(error.description == "menu.json: not valid JSON or the top level is not an object")
        #expect(error.isFatal)
        #expect(error.entryPath == nil)
    }

    @Test(arguments: [
        ([2], "menu.json: slots[2]: entry is not a JSON object"),
        ([0, 3], "menu.json: slots[0].submenu[3]: entry is not a JSON object"),
    ] as [([Int], String)])
    func entryPathFormat(path: [Int], text: String) {
        let error = MenuLoadError(source: "menu.json", entryPath: path, reason: .invalidEntry)
        #expect(error.description == text)
        #expect(!error.isFatal)
    }

    @Test func unknownActionNamesNeverIncludeTheMenuAction() {
        #expect(!MenuLoadError.Reason.unknownAction("x").description.contains("openAppMenu"))
    }

    @Test func longEchoedNamesAreShortened() {
        let long = String(repeating: "x", count: 5_000)
        for reason: MenuLoadError.Reason in [.unknownAction(long), .unknownDirection(long), .actionNotAllowed(long)] {
            let text = reason.description
            #expect(!text.contains(String(repeating: "x", count: MenuLoadError.Reason.maxEchoedLength + 1)))
            #expect(text.contains("…"))
            #expect(text.count < 400)
        }
    }

    @Test func shortNamesAreEchoedUnchanged() {
        #expect(MenuLoadError.Reason.shortened("nope") == "nope")
        let edge = String(repeating: "y", count: MenuLoadError.Reason.maxEchoedLength)
        #expect(MenuLoadError.Reason.shortened(edge) == edge)
    }

    @Test func errorsAreEquatable() {
        let a = MenuLoadError(source: "a.json", entryPath: [1], reason: .missingTitle)
        #expect(a == MenuLoadError(source: "a.json", entryPath: [1], reason: .missingTitle))
        #expect(a != MenuLoadError(source: "a.json", entryPath: [2], reason: .missingTitle))
    }
}
