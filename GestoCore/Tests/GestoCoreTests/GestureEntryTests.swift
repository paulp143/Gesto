import Testing
@testable import GestoCore

@Suite("Entering a gesture")
struct GestureEntryTests {
    @Test func gestureEntryAppendsADirection() {
        #expect(GestureEntry.appending(.up, to: Gesture(.left), maximum: 8) == Gesture(.left, .up))
        #expect(GestureEntry.appending(.left, to: Gesture.empty, maximum: 8) == Gesture(.left))
    }

    @Test func gestureEntryRejectsRepeatsAndCaps() {
        #expect(GestureEntry.appending(.left, to: Gesture(.left), maximum: 8) == Gesture(.left))
        #expect(GestureEntry.appending(.down, to: Gesture(.left, .up), maximum: 2) == Gesture(.left, .up))
    }

    @Test func gestureEntryRemovesTheLastDirection() {
        #expect(GestureEntry.removingLast(from: Gesture(.left, .up)) == Gesture(.left))
        #expect(GestureEntry.removingLast(from: Gesture(.left)).isEmpty)
        #expect(GestureEntry.removingLast(from: Gesture.empty).isEmpty)
    }
}
