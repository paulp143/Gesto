import GestoCore
import Testing

@Suite("GesturePresentation")
struct GesturePresentationTests {
    @Test("direction names", arguments: [
        (Direction.up, "nach oben"),
        (Direction.down, "nach unten"),
        (Direction.left, "nach links"),
        (Direction.right, "nach rechts"),
    ])
    func directionNames(_ direction: Direction, _ name: String) {
        #expect(GesturePresentation.name(for: direction) == name)
    }

    @Test("gesture labels")
    func gestureLabels() {
        #expect(GesturePresentation.accessibilityLabel(for: Gesture(.up, .left)) == "nach oben, nach links")
        #expect(GesturePresentation.accessibilityLabel(for: Gesture(.left)) == "nach links")
        #expect(GesturePresentation.accessibilityLabel(for: .empty) == "keine Geste")
    }

    @Test("short words for card titles", arguments: [
        (Direction.up, "hoch"),
        (Direction.down, "runter"),
        (Direction.left, "links"),
        (Direction.right, "rechts"),
    ])
    func shortWords(_ direction: Direction, _ word: String) {
        #expect(GesturePresentation.word(for: direction) == word)
    }

    @Test("readable gesture names")
    func readableNames() {
        #expect(GesturePresentation.readableName(for: Gesture(.up)) == "Hoch")
        #expect(GesturePresentation.readableName(for: Gesture(.up, .left)) == "Hoch, dann links")
        #expect(GesturePresentation.readableName(for: Gesture(.down, .right, .up)) == "Runter, dann rechts, dann hoch")
        #expect(GesturePresentation.readableName(for: .empty) == "Keine Geste")
    }

    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(GesturePresentation.word(for: .up) == "up")
            #expect(GesturePresentation.emptyGestureName == "No gesture")
            #expect(GesturePresentation.accessibilityLabel(for: .empty) == "no gesture")
        }
    }
}
