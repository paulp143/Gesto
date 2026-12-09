import Testing
@testable import GestoCore

@Suite("MenuPressHold")
struct MenuPressHoldTests {
    @Test func startsIdle() {
        #expect(!MenuPressHold().isActive)
    }

    @Test func holdsAndReleasesEachButtonIndependently() {
        var hold = MenuPressHold()
        for button in PointerButton.allCases {
            hold.hold(button)
            #expect(hold.isHeld(button))
            #expect(hold.isActive)
            for other in PointerButton.allCases where other != button {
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
        hold.hold(.other)
        hold.isCancelKeyHeld = true
        hold.reset()
        #expect(!hold.isActive)
        #expect(!hold.isHeld(.primary))
        #expect(!hold.isHeld(.other))
    }
}
