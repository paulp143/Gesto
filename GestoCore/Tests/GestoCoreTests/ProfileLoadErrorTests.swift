import Testing
@testable import GestoCore

@Suite("ProfileLoadError")
struct ProfileLoadErrorTests {
    @Test("reason texts", arguments: [
        (ProfileLoadError.Reason.unreadableFile, "file could not be read"),
        (.invalidJSON, "not valid JSON or the top level is not an object"),
        (.unsupportedFormatVersion, "formatVersion must be 1"),
        (.missingBundleIdentifier, "bundleIdentifier is missing, not a string or empty"),
        (.missingBindings, "bindings is missing or not an array"),
        (.duplicateBundleIdentifier(firstSource: "a.json"), "bundle identifier is already defined in a.json; file ignored"),
        (.invalidEntry, "entry is not a JSON object"),
        (.missingField("gesture"), "gesture is missing"),
        (.wrongType(field: "action", expected: "a string"), "action must be a string"),
        (.emptyGesture, "gesture must contain at least one direction"),
        (.unknownDirection("upp"), "unknown direction \"upp\" (known: up, down, left, right)"),
        (.repeatedDirection(.up), "direction \"up\" repeats; neighboring directions must differ"),
        (.gestureTooLong(count: 9, maximum: 8), "gesture has 9 directions; at most 8 can be recognized"),
        (.missingAction, "entry needs either action or shortcut"),
        (.conflictingAction, "entry has both action and shortcut; use one"),
        (.unknownAction("undoo"), "unknown action \"undoo\" (known: \(GestureAction.allCases.map(\.rawValue).joined(separator: ", ")))"),
        (.unexpectedTitle, "title is only allowed together with shortcut"),
        (.missingTitle, "a shortcut needs a non-empty title"),
        (.unsupportedKey("F5"), "key \"F5\" is not supported; use one lowercase character of a-z, 0-9 or -=[]\\;',./`, or one of leftArrow, rightArrow, upArrow, downArrow, tab, space, escape, pageUp, pageDown, home, end, backspace"),
        (.unknownModifier("cmd"), "unknown modifier \"cmd\" (known: command, shift, option, control)"),
        (.missingCommandModifier, "shortcut needs command or control"),
        (.duplicateGesture(gesture: Gesture(.down), firstEntryIndex: 0), "gesture ↓ is already bound by bindings[0]"),
    ] as [(ProfileLoadError.Reason, String)])
    func reasonText(_ reason: ProfileLoadError.Reason, _ text: String) {
        #expect(reason.description == text)
    }

    @Test func fileLevelFormat() {
        let error = ProfileLoadError(source: "a.json", reason: .invalidJSON)
        #expect(error.description == "a.json: not valid JSON or the top level is not an object")
        #expect(error.isFatal)
    }

    @Test func entryLevelFormat() {
        let error = ProfileLoadError(source: "a.json", entryIndex: 2, reason: .missingTitle)
        #expect(error.description == "a.json: bindings[2]: a shortcut needs a non-empty title")
        #expect(!error.isFatal)
    }
}
