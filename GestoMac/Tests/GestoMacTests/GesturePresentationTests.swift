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
}
