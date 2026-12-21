import Foundation
import Testing
@testable import GestoCore

/// Raw values that profiles and stored settings contain are part of the public interface from 1.0.
/// The lists are written out here, not generated from `allCases`, so a rename or an added case fails.
/// See dev-docs/public-interface.md (issue #270).
@Suite("Public interface vocabulary")
struct PublicInterfaceVocabularyTests {
    @Test func gestureActionNames() {
        let names: Set<String> = [
            "back", "forward", "undo", "redo", "closeTab", "reopenTab", "closeWindow", "hideApp",
            "openSettings", "openAppMenu", "quitApp", "newWindow", "save", "saveAs", "newFolder",
            "rename", "selectAll", "copy", "paste", "cut", "italic", "toggleSidebar", "openHelp",
            "spotlight", "find", "switchApp", "screenshot", "openGestoSettings", "searchMenu", "appFunctionMenu",
        ]
        #expect(Set(GestureAction.allCases.map(\.rawValue)) == names)
        #expect(GestureAction.allCases.count == 30)
    }

    @Test func systemFunctionNames() {
        let names: Set<String> = [
            "volumeUp", "volumeDown", "toggleMute", "brightnessUp", "brightnessDown", "missionControl", "playPause",
        ]
        #expect(Set(SystemFunction.allCases.map(\.rawValue)) == names)
    }

    @Test func directionNames() {
        #expect(Set(Direction.allCases.map(\.rawValue)) == ["up", "down", "left", "right"])
    }

    @Test func menuDirectionNames() {
        let names: Set<String> = ["up", "upRight", "right", "downRight", "down", "downLeft", "left", "upLeft"]
        #expect(Set(MenuDirection.allCases.map(\.rawValue)) == names)
    }

    @Test func languagePreferenceNames() {
        #expect(Set(LanguagePreference.allCases.map(\.rawValue)) == ["system", "de", "en"])
    }

    @Test func modifierNames() {
        #expect(ShortcutModifiers.knownNames == ["command", "shift", "option", "control"])
    }

    @Test func specialKeyNames() {
        let names: Set<String> = [
            "leftArrow", "rightArrow", "upArrow", "downArrow", "tab", "space", "escape",
            "pageUp", "pageDown", "home", "end", "backspace",
        ]
        #expect(Set(SpecialKey.allCases.map(\.rawValue)) == names)
    }

    @Test func supportedPrintableKeys() {
        #expect(KeyCombination.supportedKeys == #"abcdefghijklmnopqrstuvwxyz0123456789-=[]\;',./`"#)
    }

    @Test func triggerPresetIdentifiers() {
        let identifiers: Set<String> = [
            "secondaryButtonDrag", "middleButtonDrag", "optionPrimaryButtonDrag",
            "controlPrimaryButtonDrag", "shiftPrimaryButtonDrag",
        ]
        #expect(Set(GestureTrigger.presets.compactMap(\.presetIdentifier)) == identifiers)
    }

    @Test func numericLimits() {
        #expect(ProfileDecoder.formatVersion == 1)
        #expect(RecognizerConfiguration.defaultMaximumDirections == 8)
        #expect(UsageFileFormat.currentFormat == 1)
        #expect(UsageFileFormat.fileName(year: 2027) == "usage-2027.json")
    }

    @Test func wrappedNotificationStateKeys() throws {
        let text = #"{"notifiedYear":2026,"permissionRequestedYear":2026}"#
        let state = try JSONDecoder().decode(WrappedNotificationState.self, from: Data(text.utf8))
        #expect(state == WrappedNotificationState(notifiedYear: 2026, permissionRequestedYear: 2026))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(String(decoding: try encoder.encode(state), as: UTF8.self) == text)
    }
}
