import Foundation
import Testing
@testable import GestoCore

@Suite("Binding overrides")
struct BindingOverrideTests {
    private func decode(_ json: String) -> [Gesture: BindingOverride] {
        guard let data = json.data(using: .utf8),
              let entries = try? JSONDecoder().decode([LossyBindingOverrideEntry].self, from: data) else {
            return [:]
        }
        return BindingOverrideCoding.decode(entries)
    }

    @Test("Decodes action entry")
    func actionEntry() {
        let json = """
        [{"gesture": ["up", "left"], "action": "redo"}]
        """
        let result = decode(json)
        #expect(result == [Gesture([.up, .left]): .bound(.builtIn(.redo))])
    }

    @Test("Decodes system entry")
    func systemEntry() {
        let json = """
        [{"gesture": ["down", "left"], "system": "volumeUp"}]
        """
        let result = decode(json)
        #expect(result == [Gesture([.down, .left]): .bound(.system(.volumeUp))])
    }

    @Test("Decodes user shortcut entry")
    func userShortcutEntry() {
        let json = """
        [{"gesture": ["right", "up"], "userShortcut": "A"}]
        """
        let result = decode(json)
        #expect(result == [Gesture([.right, .up]): .bound(.userShortcut(id: "A"))])
    }

    @Test("Decodes removed: true as .removed")
    func removedTrue() {
        let json = """
        [{"gesture": ["down"], "removed": true}]
        """
        let result = decode(json)
        #expect(result == [Gesture([.down]): .removed])
    }

    @Test("Discards removed: false")
    func removedFalse() {
        let json = """
        [{"gesture": ["down"], "removed": false}]
        """
        let result = decode(json)
        #expect(result.isEmpty)
    }

    @Test("Discards entry with two action keys")
    func twoActionKeysDiscarded() {
        let json = """
        [{"gesture": ["up"], "action": "redo", "system": "volumeUp"}]
        """
        let result = decode(json)
        #expect(result.isEmpty)
    }

    @Test("Discards entry with no action key")
    func noActionKeyDiscarded() {
        let json = """
        [{"gesture": ["up"]}]
        """
        let result = decode(json)
        #expect(result.isEmpty)
    }

    @Test("Discards unknown action or unknown system function")
    func unknownActionOrSystemDiscarded() {
        let json = """
        [
          {"gesture": ["up"], "action": "unknownAction"},
          {"gesture": ["down"], "system": "unknownSystem"}
        ]
        """
        let result = decode(json)
        #expect(result.isEmpty)
    }

    @Test("Discards empty and whitespace/newline-only userShortcut and trims valid IDs")
    func emptyOrWhitespaceUserShortcutDiscarded() {
        let json = """
        [
          {"gesture": ["up"], "userShortcut": ""},
          {"gesture": ["down"], "userShortcut": "   "},
          {"gesture": ["left"], "userShortcut": "\\n\\t"},
          {"gesture": ["up", "down"], "userShortcut": "sc\\n1"},
          {"gesture": ["right"], "userShortcut": "  sc-1 \\n"}
        ]
        """
        let result = decode(json)
        #expect(result == [Gesture([.right]): .bound(.userShortcut(id: "sc-1"))])
    }

    @Test("Discards non-object elements while retaining neighbors")
    func nonObjectElementsDiscarded() {
        let json = """
        [
          1,
          {"gesture": ["up"], "action": "undo"},
          "x",
          null,
          {"gesture": ["down"], "action": "redo"}
        ]
        """
        let result = decode(json)
        #expect(result == [
            Gesture([.up]): .bound(.builtIn(.undo)),
            Gesture([.down]): .bound(.builtIn(.redo))
        ])
    }

    @Test("Discards invalid gestures and keeps valid 8-direction gestures")
    func invalidGesturesDiscarded() {
        // empty, equal neighbors, unknown direction, 9 directions vs 8 directions
        let eightDirections = ["up", "down", "left", "right", "up", "down", "left", "right"]
        let nineDirections = ["up", "down", "left", "right", "up", "down", "left", "right", "up"]
        let json = """
        [
          {"gesture": [], "action": "undo"},
          {"gesture": ["up", "up"], "action": "undo"},
          {"gesture": ["north"], "action": "undo"},
          {"gesture": \(nineDirections), "action": "undo"},
          {"gesture": \(eightDirections), "action": "redo"}
        ]
        """
        let result = decode(json)
        #expect(result == [Gesture([.up, .down, .left, .right, .up, .down, .left, .right]): .bound(.builtIn(.redo))])
    }

    @Test("Duplicate gesture: first entry wins")
    func duplicateGestureFirstWins() {
        let json = """
        [
          {"gesture": ["up"], "action": "undo"},
          {"gesture": ["up"], "action": "redo"}
        ]
        """
        let result = decode(json)
        #expect(result == [Gesture([.up]): .bound(.builtIn(.undo))])
    }

    @Test("Round-trip encoding and decoding preserves all four variants")
    func roundTripAllVariants() throws {
        let original: [Gesture: BindingOverride] = [
            Gesture([.up]): .bound(.builtIn(.undo)),
            Gesture([.down]): .bound(.system(.volumeDown)),
            Gesture([.left]): .bound(.userShortcut(id: "custom-1")),
            Gesture([.right]): .removed
        ]
        let encoded = BindingOverrideCoding.encodedEntries(original)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(encoded)
        let entries = try JSONDecoder().decode([LossyBindingOverrideEntry].self, from: data)
        let decoded = BindingOverrideCoding.decode(entries)
        #expect(decoded == original)
    }

    @Test("encodedEntries sorts by precedesInHints and formats JSON exactly")
    func encodedEntriesSortingAndFormat() throws {
        // ↓ ([.down]) vs ↑← ([.up, .left]) vs ↓←↑ ([.down, .left, .up])
        let gDown = Gesture([.down])
        let gUpLeft = Gesture([.up, .left])
        let gDownLeftUp = Gesture([.down, .left, .up])

        let overrides: [Gesture: BindingOverride] = [
            gDownLeftUp: .bound(.system(.toggleMute)),
            gUpLeft: .bound(.builtIn(.redo)),
            gDown: .removed
        ]
        let encoded = BindingOverrideCoding.encodedEntries(overrides)
        #expect(encoded.map(\.gesture) == [
            ["down"],
            ["up", "left"],
            ["down", "left", "up"]
        ])

        let single: [Gesture: BindingOverride] = [
            gUpLeft: .bound(.builtIn(.redo))
        ]
        let singleEncoded = BindingOverrideCoding.encodedEntries(single)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(singleEncoded.first)
        let jsonString = String(data: data, encoding: .utf8)
        #expect(jsonString == #"{"action":"redo","gesture":["up","left"]}"#)
    }

    @Test("Decodes profile shortcut entry with trimming")
    func profileShortcutEntry() {
        let json = """
        [{"gesture": ["down", "up"], "profileShortcut": " Reload Window "}]
        """
        let result = decode(json)
        #expect(result == [Gesture([.down, .up]): .bound(.profileShortcut(title: "Reload Window"))])
    }

    @Test("Rejects invalid profileShortcut values")
    func invalidProfileShortcutValues() {
        let empty = """
        [{"gesture": ["down", "up"], "profileShortcut": ""}]
        """
        #expect(decode(empty).isEmpty)

        let whitespace = """
        [{"gesture": ["down", "up"], "profileShortcut": "   "}]
        """
        #expect(decode(whitespace).isEmpty)

        let control = """
        [{"gesture": ["down", "up"], "profileShortcut": "a\u{0007}"}]
        """
        #expect(decode(control).isEmpty)

        let number = """
        [{"gesture": ["down", "up"], "profileShortcut": 5}]
        """
        #expect(decode(number).isEmpty)
    }

    @Test("Rejects entry with profileShortcut and action together")
    func rejectsProfileShortcutWithAction() {
        let json = """
        [{"gesture": ["down", "up"], "profileShortcut": "Reload Window", "action": "undo"}]
        """
        #expect(decode(json).isEmpty)
    }

    @Test("Round-trip encodes profileShortcut without other keys")
    func roundTripProfileShortcut() throws {
        let original: [Gesture: BindingOverride] = [
            Gesture([.down, .up]): .bound(.profileShortcut(title: "Reload Window"))
        ]
        let encoded = BindingOverrideCoding.encodedEntries(original)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(encoded.first)
        let jsonString = String(data: data, encoding: .utf8)
        #expect(jsonString == #"{"gesture":["down","up"],"profileShortcut":"Reload Window"}"#)

        let decoded = BindingOverrideCoding.decode(try JSONDecoder().decode([LossyBindingOverrideEntry].self, from: try encoder.encode(encoded)))
        #expect(decoded == original)
    }

    @Test("activateApp round-trips with exact JSON shape")
    func activateAppRoundTrips() throws {
        let original: [Gesture: BindingOverride] = [
            Gesture([.left, .right, .up]): .bound(.activateApp(.finder))
        ]
        let encoded = BindingOverrideCoding.encodedEntries(original)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(encoded.first)
        let jsonString = String(data: data, encoding: .utf8)
        #expect(jsonString == #"{"activateApp":{"bundleIdentifier":"com.apple.finder","name":"Finder"},"gesture":["left","right","up"]}"#)

        let decoded = BindingOverrideCoding.decode(try JSONDecoder().decode([LossyBindingOverrideEntry].self, from: try encoder.encode(encoded)))
        #expect(decoded == original)
    }

    @Test("activateApp without name uses identifier")
    func activateAppWithoutNameUsesIdentifier() {
        let json = #"[{"gesture": ["down"], "activateApp": {"bundleIdentifier": "com.apple.Safari"}}]"#
        #expect(decode(json) == [Gesture([.down]): .bound(.activateApp(LauncherApp(bundleIdentifier: "com.apple.Safari", name: "")!))])
    }

    @Test("activateApp with invalid identifier is dropped")
    func activateAppInvalidIdentifierDropped() {
        let json = #"[{"gesture": ["down"], "activateApp": {"bundleIdentifier": "  ", "name": "X"}}]"#
        #expect(decode(json).isEmpty)
    }

    @Test("activateApp non-object is dropped")
    func activateAppNonObjectDropped() {
        let json = #"[{"gesture": ["down"], "activateApp": "com.apple.finder"}]"#
        #expect(decode(json).isEmpty)
    }

    @Test("activateApp plus action in same entry is dropped")
    func activateAppPlusActionDropped() {
        let json = #"[{"gesture": ["down"], "activateApp": {"bundleIdentifier": "com.apple.finder", "name": "Finder"}, "action": "undo"}]"#
        #expect(decode(json).isEmpty)
    }

    @Test("legacy openFinder action maps to Finder")
    func legacyOpenFinderActionMapsToFinder() {
        let json = #"[{"gesture": ["left", "right", "up"], "action": "openFinder"}]"#
        #expect(decode(json) == [Gesture([.left, .right, .up]): .bound(.activateApp(.finder))])
    }
}
