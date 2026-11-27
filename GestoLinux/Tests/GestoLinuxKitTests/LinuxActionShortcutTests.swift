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
}
