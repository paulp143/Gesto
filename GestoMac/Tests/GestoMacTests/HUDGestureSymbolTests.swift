import AppKit
import GestoCore
import Testing

@MainActor
@Suite("HUD gesture symbol (issue #305)")
struct HUDGestureSymbolTests {
    @Test func oneOrTwoDirectionsGiveATemplateImage() throws {
        let image = try #require(HUDGestureSymbol.image(for: Gesture(.up, .left)))
        #expect(image.size == NSSize(width: 34, height: 34))
        #expect(image.isTemplate)
    }

    @Test func moreThanTwoDirectionsAndTheEmptyGestureHaveNoSymbol() {
        #expect(HUDGestureSymbol.image(for: Gesture(.up, .left, .down)) == nil)
        #expect(HUDGestureSymbol.image(for: Gesture.empty) == nil)
    }

    @Test func everyGestureWithOneOrTwoDirectionsHasASymbol() {
        let directions: [Direction] = [.up, .down, .left, .right]
        var gestures: [Gesture] = directions.map { Gesture($0) }
        for first in directions {
            for second in directions where first != second {
                gestures.append(Gesture(first, second))
            }
        }
        #expect(gestures.count == 16)
        for gesture in gestures {
            #expect(HUDGestureSymbol.image(for: gesture) != nil)
        }
    }
}
