import Testing
@testable import GestoCore

@Suite("Gesture")
struct GestureTests {
    @Test func mergesConsecutiveDuplicates() {
        #expect(Gesture([.right, .right, .down, .down, .down]).directions == [.right, .down])
    }

    @Test func keepsNonAdjacentRepeats() {
        #expect(Gesture([.up, .down, .up]).directions == [.up, .down, .up])
    }

    @Test func variadicAndArrayInitAreEqual() {
        #expect(Gesture(.up, .left) == Gesture([.up, .left]))
    }

    @Test func duplicatesAreEqualForLookup() {
        #expect(Gesture(.right, .right) == Gesture(.right))
        #expect(Gesture(.right, .right).hashValue == Gesture(.right).hashValue)
    }

    @Test func emptyGesture() {
        #expect(Gesture([]).isEmpty)
        #expect(Gesture.empty.isEmpty)
        #expect(Gesture([]) == Gesture.empty)
    }

    @Test func descriptionUsesArrows() {
        #expect(Gesture(.up, .down, .left, .right).description == "↑↓←→")
        #expect(Gesture.empty.description == "")
    }

    @Test func directionRawValuesAreStable() {
        #expect(Direction.allCases.map(\.rawValue) == ["up", "down", "left", "right"])
    }
}
