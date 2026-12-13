import Testing
@testable import GestoCore

@Suite("MenuPressHold")
struct MenuPressHoldTests {
    private static let allButtons: [PointerButton] = [.primary, .secondary, .middle, .other(3)]

    @Test func startsIdle() {
        #expect(!MenuPressHold().isActive)
    }

    @Test func holdsAndReleasesEachButtonIndependently() {
        var hold = MenuPressHold()
        for button in Self.allButtons {
            hold.hold(button)
            #expect(hold.isHeld(button))
            #expect(hold.isActive)
            for other in Self.allButtons where other != button {
                #expect(!hold.isHeld(other))
            }
            hold.release(button)
            #expect(!hold.isHeld(button))
            #expect(!hold.isActive)
        }
    }

    @Test func cancelKeyAloneKeepsTheHoldActive() {
        var hold = MenuPressHold()
        hold.isCancelKeyHeld = true
        #expect(hold.isActive)
        hold.isCancelKeyHeld = false
        #expect(!hold.isActive)
    }

    @Test func resetClearsButtonsAndCancelKey() {
        var hold = MenuPressHold()
        hold.hold(.primary)
        hold.hold(.other(3))
        hold.isCancelKeyHeld = true
        hold.reset()
        #expect(!hold.isActive)
        #expect(!hold.isHeld(.primary))
        #expect(!hold.isHeld(.other(3)))
    }
}
