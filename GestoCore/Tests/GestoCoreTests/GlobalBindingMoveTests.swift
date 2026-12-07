import Foundation
import Testing
@testable import GestoCore

@Suite("Global binding move")
struct GlobalBindingMoveTests {
    let defaults = ActionMap.globalDefaults
    let left = Gesture(.left)
    let right = Gesture(.right)
    let down = Gesture(.down)
    let leftDown = Gesture(.left, .down)
    let downLeft = Gesture(.right, .down, .right)
    let upLeft = Gesture(.up, .left)
    let upDownUp = Gesture(.up, .down, .up)

    @Test("1. Moving standard back (left) to free gesture (left-down)")
    func moveStandardBackToFreeGesture() {
        var s = GestoSettings()
        let result = s.moveGlobalBinding(from: left, to: leftDown, defaults: defaults)
        #expect(result == true)
        #expect(s.globalBindingOverrides == [left: .removed, leftDown: .bound(.builtIn(.back))])
        let bindings = s.globalBindings(defaults: defaults)
        #expect(bindings.action(for: leftDown) == .builtIn(.back))
        #expect(bindings.action(for: left) == nil)
    }

    @Test("2. Moving added source drops old entry and binds target")
    func moveAddedSource() {
        var s = GestoSettings()
        s.globalBindingOverrides[downLeft] = .bound(.system(.volumeUp))

        let result = s.moveGlobalBinding(from: downLeft, to: upDownUp, defaults: defaults)
        #expect(result == true)
        #expect(s.globalBindingOverrides[downLeft] == nil)
        #expect(s.globalBindingOverrides[upDownUp] == .bound(.system(.volumeUp)))
        #expect(s.globalBindings(defaults: defaults).action(for: upDownUp) == .system(.volumeUp))
    }

    @Test("3. Moving changed default gesture to free gesture")
    func moveChangedDefaultGesture() {
        var s = GestoSettings()
        s.setGlobalBinding(.builtIn(.redo), for: upLeft, defaults: defaults)

        let result = s.moveGlobalBinding(from: upLeft, to: downLeft, defaults: defaults)
        #expect(result == true)
        #expect(s.globalBindingOverrides[upLeft] == .removed)
        #expect(s.globalBindingOverrides[downLeft] == .bound(.builtIn(.redo)))
        #expect(s.globalBindings(defaults: defaults).action(for: downLeft) == .builtIn(.redo))
    }

    @Test("4. Restoring default by moving back from another gesture")
    func moveBackToDefaultRestoresDefault() {
        var s = GestoSettings()
        s.setGlobalBinding(nil, for: left, defaults: defaults)
        s.setGlobalBinding(.builtIn(.back), for: leftDown, defaults: defaults)

        let result = s.moveGlobalBinding(from: leftDown, to: left, defaults: defaults)
        #expect(result == true)
        #expect(s.globalBindingOverrides == [:])
        #expect(s.globalBindings(defaults: defaults).action(for: left) == .builtIn(.back))
        #expect(s.globalBindings(defaults: defaults).action(for: leftDown) == nil)
    }

    @Test("5. Target equals source returns false and changes nothing")
    func targetEqualsSourceReturnsFalse() {
        var s = GestoSettings()
        let before = s
        let result = s.moveGlobalBinding(from: left, to: left, defaults: defaults)
        #expect(result == false)
        #expect(s == before)
    }

    @Test("6. Empty target returns false and changes nothing")
    func emptyTargetReturnsFalse() {
        var s = GestoSettings()
        let before = s
        let result = s.moveGlobalBinding(from: left, to: Gesture([]), defaults: defaults)
        #expect(result == false)
        #expect(s == before)
    }

    @Test("7. Target with another action returns false and changes nothing")
    func targetWithAnotherActionReturnsFalse() {
        var s = GestoSettings()
        let before = s
        let result = s.moveGlobalBinding(from: left, to: right, defaults: defaults)
        #expect(result == false)
        #expect(s == before)
    }

    @Test("8. Target with same action returns false and changes nothing")
    func targetWithSameActionReturnsFalse() {
        var s = GestoSettings()
        s.setGlobalBinding(.builtIn(.back), for: leftDown, defaults: defaults)
        let before = s
        let result = s.moveGlobalBinding(from: leftDown, to: left, defaults: defaults)
        #expect(result == false)
        #expect(s == before)
    }

    @Test("9. Removed or unbound source returns false and changes nothing")
    func removedOrUnboundSourceReturnsFalse() {
        var s = GestoSettings()
        s.setGlobalBinding(nil, for: left, defaults: defaults)
        let beforeRemoved = s
        let resultRemoved = s.moveGlobalBinding(from: left, to: leftDown, defaults: defaults)
        #expect(resultRemoved == false)
        #expect(s == beforeRemoved)

        var s2 = GestoSettings()
        let beforeUnbound = s2
        let resultUnbound = s2.moveGlobalBinding(from: upDownUp, to: leftDown, defaults: defaults)
        #expect(resultUnbound == false)
        #expect(s2 == beforeUnbound)
    }

    @Test("10. Source with unknown shortcut ID returns false and changes nothing")
    func sourceWithUnknownShortcutReturnsFalse() {
        var s = GestoSettings()
        s.globalBindingOverrides[downLeft] = .bound(.userShortcut(id: "missing-id"))
        let before = s
        let result = s.moveGlobalBinding(from: downLeft, to: upDownUp, defaults: defaults)
        #expect(result == false)
        #expect(s == before)
    }

    @Test("11. Target with override on unknown shortcut ID returns false and changes nothing")
    func targetWithUnknownShortcutReturnsFalse() {
        var s = GestoSettings()
        s.globalBindingOverrides[downLeft] = .bound(.userShortcut(id: "missing-id"))
        let before = s
        let result = s.moveGlobalBinding(from: left, to: downLeft, defaults: defaults)
        #expect(result == false)
        #expect(s == before)
    }

    @Test("12. Moving openAppMenu updates globalGestures and ActionResolver")
    func moveOpenAppMenuUpdatesResolver() {
        var s = GestoSettings()
        let result = s.moveGlobalBinding(from: down, to: leftDown, defaults: defaults)
        #expect(result == true)
        #expect(s.globalGestures(for: .builtIn(.openAppMenu), defaults: defaults) == [leftDown])

        let resolver = ActionResolver(bindings: s.globalBindings(defaults: defaults))
        #expect(resolver.resolve(leftDown).opensMenu == true)
        #expect(resolver.resolve(down).opensMenu == false)
    }

    @Test("13. disabledActions and userShortcuts stay unchanged after move")
    func disabledActionsAndUserShortcutsStayUnchanged() {
        var s = GestoSettings()
        s.disabledActions = [.undo]
        let keys = KeyCombination(key: "c", modifiers: [.command])!
        let shortcut = UserShortcut(id: "custom", title: "Custom", keys: keys)!
        s.userShortcuts = [shortcut]
        let beforeDisabled = s.disabledActions
        let beforeShortcuts = s.userShortcuts

        let result = s.moveGlobalBinding(from: left, to: leftDown, defaults: defaults)
        #expect(result == true)
        #expect(s.disabledActions == beforeDisabled)
        #expect(s.userShortcuts == beforeShortcuts)
    }

    @Test("14. Round-trip encoding/decoding survives restart")
    func roundTripEncodingSurvivesRestart() throws {
        var s = GestoSettings()
        s.moveGlobalBinding(from: left, to: leftDown, defaults: defaults)
        let data = try s.encodedData()
        let decoded = GestoSettings.decoded(from: data)
        #expect(decoded == s)
    }

    @Test("15. Empty source returns false and changes nothing")
    func emptySourceReturnsFalse() {
        var s = GestoSettings()
        let before = s
        let result = s.moveGlobalBinding(from: Gesture([]), to: leftDown, defaults: defaults)
        #expect(result == false)
        #expect(s == before)
    }

    @Test("16. Moving different action to removed default gesture creates changed override")
    func moveDifferentActionToRemovedDefault() {
        var s = GestoSettings()
        s.setGlobalBinding(nil, for: down, defaults: defaults)
        #expect(s.globalBindingOverrides[down] == .removed)

        let result = s.moveGlobalBinding(from: left, to: down, defaults: defaults)
        #expect(result == true)
        #expect(s.globalBindingOverrides[left] == .removed)
        #expect(s.globalBindingOverrides[down] == .bound(.builtIn(.back)))

        let entries = s.globalBindingEntries(defaults: defaults)
        let downEntry = entries.first { $0.gesture == down }
        #expect(downEntry?.origin == .changed(default: .builtIn(.openAppMenu)))
    }

    @Test("17. Moving row bound to valid user shortcut preserves shortcut ID")
    func moveValidUserShortcut() {
        var s = GestoSettings()
        let keys = KeyCombination(key: "k", modifiers: [.command])!
        let shortcut = UserShortcut(id: "search", title: "Search", keys: keys)!
        s.userShortcuts = [shortcut]
        s.setGlobalBinding(.userShortcut(id: "search"), for: leftDown, defaults: defaults)

        let result = s.moveGlobalBinding(from: leftDown, to: upDownUp, defaults: defaults)
        #expect(result == true)
        #expect(s.globalBindingOverrides[leftDown] == nil)
        #expect(s.globalBindingOverrides[upDownUp] == .bound(.userShortcut(id: "search")))
        #expect(s.globalBindings(defaults: defaults).action(for: upDownUp) == .custom(CustomAction(title: "Search", keys: keys, userShortcutID: "search")))
    }
}
