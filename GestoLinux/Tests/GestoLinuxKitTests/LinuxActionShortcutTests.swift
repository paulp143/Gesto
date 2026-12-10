import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("LinuxActionShortcut")
struct LinuxActionShortcutTests {
    private static func stroke(_ action: GestureAction) -> LinuxKeyStroke? {
        LinuxActionShortcut.keys(for: action).flatMap { LinuxKeyStroke($0) }
    }

    @Test func closeWindowIsCtrlW() {
        #expect(Self.stroke(.closeWindow) == LinuxKeyStroke(KeyCombination(key: "w", modifiers: .control)!))
    }

    @Test func closeTabIsCtrlW() {
        #expect(Self.stroke(.closeTab) == LinuxKeyStroke(KeyCombination(key: "w", modifiers: .control)!))
    }

    @Test func reopenTabIsCtrlShiftT() {
        #expect(Self.stroke(.reopenTab) == LinuxKeyStroke(KeyCombination(key: "t", modifiers: [.control, .shift])!))
    }

    /// Hiding an app has no common shortcut on Linux desktops.
    @Test func hideAppIsNil() {
        #expect(LinuxActionShortcut.keys(for: .hideApp) == nil)
    }

    /// The search menu is opened by Gesto itself (#230); it sends no key.
    @Test func searchMenuHasNoKey() {
        #expect(LinuxActionShortcut.keys(for: .searchMenu) == nil)
    }

    @Test func searchMenuIsPerformable() {
        #expect(LinuxActionMap.isPerformable(.builtIn(.searchMenu)))
    }

    @Test func defaultsBindDownRightToSearchMenu() {
        #expect(LinuxActionMap.defaults.action(for: Gesture(.down, .right)) == .searchMenu)
    }

    @Test func backIsAltLeft() throws {
        let stroke = try #require(Self.stroke(.back))
        #expect(stroke.modifiers == [LinuxKeyCode.leftAlt])
        #expect(stroke.key == LinuxKeyCode.code(for: SpecialKey.leftArrow))
    }

    @Test func undoAndRedo() throws {
        #expect(try #require(Self.stroke(.undo)).modifiers == [LinuxKeyCode.leftCtrl])
        #expect(try #require(Self.stroke(.redo)).modifiers == [LinuxKeyCode.leftCtrl, LinuxKeyCode.leftShift])
    }

    @Test func quitAppIsNil() {
        #expect(LinuxActionShortcut.keys(for: .quitApp) == nil)
    }

    @Test func everyMappedActionConvertsToAKeyStroke() {
        for action in GestureAction.allCases {
            if let keys = LinuxActionShortcut.keys(for: action) {
                #expect(LinuxKeyStroke(keys) != nil, "\(action)")
            }
        }
    }
    @Test func volumeKeysMap() {
        #expect(LinuxSystemFunctionKey.code(for: .volumeUp) == LinuxKeyCode.volumeUp)
        #expect(LinuxSystemFunctionKey.code(for: .volumeDown) == LinuxKeyCode.volumeDown)
        #expect(LinuxSystemFunctionKey.code(for: .toggleMute) == LinuxKeyCode.mute)
        #expect(LinuxSystemFunctionKey.code(for: .playPause) == LinuxKeyCode.playPause)
        #expect(LinuxSystemFunctionKey.code(for: .brightnessUp) == LinuxKeyCode.brightnessUp)
        #expect(LinuxSystemFunctionKey.code(for: .brightnessDown) == LinuxKeyCode.brightnessDown)
    }

    @Test func missionControlIsNil() {
        #expect(LinuxSystemFunctionKey.code(for: .missionControl) == nil)
    }

    @Test func defaultsDropQuitHideMenuAndSettings() {
        let actions = Set(LinuxActionMap.defaults.bindings.values)
        for dropped in [GestureAction.quitApp, .hideApp, .openAppMenu, .openSettings] {
            #expect(!actions.contains(dropped), "\(dropped) must not be a Linux default")
        }
        #expect(LinuxActionMap.defaults.appBindings.isEmpty)
        #expect(!LinuxActionMap.defaults.systemBindings.values.contains(.missionControl))
    }

    @Test func everyDefaultIsPerformable() {
        for (_, reference) in LinuxActionMap.defaults.allReferences {
            switch reference {
            case .builtIn(let action): #expect(LinuxActionMap.isPerformable(.builtIn(action)), "\(action)")
            case .system(let function): #expect(LinuxActionMap.isPerformable(.system(function)), "\(function)")
            default: Issue.record("unexpected default \(reference)")
            }
        }
    }

    @Test func defaultsKeepBackForwardUndoRedoCloseTab() {
        let map = LinuxActionMap.defaults
        #expect(map.action(for: Gesture(.left)) == .back)
        #expect(map.action(for: Gesture(.right)) == .forward)
        #expect(map.action(for: Gesture(.up, .left)) == .undo)
        #expect(map.action(for: Gesture(.up, .right)) == .redo)
        #expect(map.action(for: Gesture(.left, .right)) == .closeTab)
        #expect(map.action(for: Gesture(.right, .down, .left, .up)) == .openGestoSettings)
    }
}
