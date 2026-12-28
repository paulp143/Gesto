import Testing
@testable import GestoCore

/// Warnings about triggers that clash with system or app gestures (issue #281). Warnings never block a trigger.
@Suite("Trigger conflicts")
struct TriggerConflictsTests {
    /// Letters and digits are typing keys; F13 (code 105) is not.
    private func isTyping(_ code: UInt16) -> Bool { code < 100 }

    private func conflicts(_ trigger: GestureTrigger, _ platform: TriggerPlatform) -> [TriggerConflict] {
        TriggerConflicts.conflicts(for: trigger, on: platform, isTypingKey: isTyping)
    }

    private func button(_ button: PointerButton, _ modifiers: PointerModifiers = []) throws -> GestureTrigger {
        try #require(GestureTrigger(button: button, modifiers: modifiers))
    }

    @Test func controlClickIsSecondaryClickOnMac() throws {
        #expect(conflicts(try button(.primary, [.control]), .macOS) == [.controlClickIsSecondaryClick])
    }

    @Test func selectionModifierOnMac() throws {
        #expect(conflicts(try button(.primary, [.shift]), .macOS) == [.selectionModifier])
        #expect(conflicts(try button(.primary, [.command]), .macOS) == [.selectionModifier])
    }

    @Test func selectionModifierOnLinux() throws {
        #expect(conflicts(try button(.primary, [.shift]), .linux) == [.selectionModifier])
        #expect(conflicts(try button(.primary, [.control]), .linux) == [.selectionModifier])
    }

    @Test func windowManagerDragOnLinux() throws {
        #expect(conflicts(try button(.primary, [.option]), .linux) == [.windowManagerDrag])
        #expect(conflicts(try button(.primary, [.command]), .linux) == [.windowManagerDrag])
        #expect(conflicts(try button(.primary, [.option]), .macOS).isEmpty)
    }

    @Test func desktopOverviewKeyOnLinux() throws {
        let superOnly = try #require(GestureTrigger(holding: [.command]))
        #expect(conflicts(superOnly, .linux) == [.desktopOverviewKey, .singleModifier])
        #expect(conflicts(superOnly, .macOS) == [.singleModifier])
    }

    @Test func typingKeyWithoutCommandOrControl() throws {
        let key = try #require(TriggerKey(code: 30, label: "A"))
        #expect(conflicts(GestureTrigger(key: key, modifiers: [.shift]), .macOS) == [.typingKey])
        #expect(conflicts(GestureTrigger(key: key), .linux) == [.typingKey])
    }

    @Test func commandOrControlKeyIsNoTypingConflict() throws {
        let key = try #require(TriggerKey(code: 30, label: "A"))
        #expect(conflicts(GestureTrigger(key: key, modifiers: [.command]), .macOS).isEmpty)
        #expect(conflicts(GestureTrigger(key: key, modifiers: [.control]), .linux).isEmpty)
    }

    @Test func functionKeyIsNoTypingConflict() throws {
        let f13 = try #require(TriggerKey(code: 105, label: "F13"))
        #expect(conflicts(GestureTrigger(key: f13), .macOS).isEmpty)
    }

    @Test func singleModifierWarns() throws {
        #expect(conflicts(try #require(GestureTrigger(holding: [.shift])), .macOS) == [.singleModifier])
        #expect(conflicts(try #require(GestureTrigger(holding: [.control, .option])), .macOS).isEmpty)
    }

    @Test func rightAndMiddleHaveNoConflicts() throws {
        #expect(conflicts(GestureTrigger.secondaryButtonDrag, .macOS).isEmpty)
        #expect(conflicts(GestureTrigger.middleButtonDrag, .linux).isEmpty)
    }

    @Test func presetsOnLinuxHaveNoMacConflicts() {
        #expect(!conflicts(GestureTrigger.controlPrimaryButtonDrag, .linux).contains(.controlClickIsSecondaryClick))
        #expect(conflicts(GestureTrigger.controlPrimaryButtonDrag, .linux) == [.selectionModifier])
    }

    private func overlap(_ first: GestureTrigger, _ second: GestureTrigger) -> [TriggerOverlap?] {
        [
            TriggerConflicts.overlap(GestureTriggers(first, second: second)),
            TriggerConflicts.overlap(GestureTriggers(second, second: first)),
        ]
    }

    @Test func aPlainButtonAlreadyCoversItsModifierForms() throws {
        #expect(overlap(.secondaryButtonDrag, try button(.secondary, [.option])) == [.alreadyCovered, .alreadyCovered])
    }

    @Test func heldModifiersStartBeforeTriggersThatNeedThem() throws {
        let hold = try #require(GestureTrigger(holding: [.control, .option]))
        let key = GestureTrigger(key: try #require(TriggerKey(code: 105, label: "F13")), modifiers: [.control, .option])
        #expect(overlap(hold, try button(.primary, [.control, .option])) == [.startsEarly, .startsEarly])
        #expect(overlap(hold, key) == [.startsEarly, .startsEarly])
        #expect(overlap(hold, try #require(GestureTrigger(holding: [.control]))) == [.startsEarly, .startsEarly])
    }

    @Test func independentTriggersDoNotOverlap() throws {
        let hold = try #require(GestureTrigger(holding: [.control, .option]))
        let f13 = GestureTrigger(key: try #require(TriggerKey(code: 105, label: "F13")))
        let controlF13 = GestureTrigger(key: try #require(TriggerKey(code: 105, label: "F13")), modifiers: [.control])
        #expect(overlap(.secondaryButtonDrag, hold) == [nil, nil])
        #expect(overlap(hold, .controlPrimaryButtonDrag) == [nil, nil])
        #expect(overlap(f13, controlF13) == [nil, nil])
        #expect(overlap(.optionPrimaryButtonDrag, .controlPrimaryButtonDrag) == [nil, nil])
        #expect(TriggerConflicts.overlap(GestureTriggers(.secondaryButtonDrag)) == nil)
    }
}
