import Foundation
import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Gesture drawing")
struct GestureDrawingTests {
    private let configuration = GestoSettings.default.recognizerConfiguration

    /// The recorded strokes of the core (issue #27 format).
    private static let fixtureNames: [String] = {
        (try? FileManager.default.contentsOfDirectory(atPath: fixtureDirectory))?
            .filter { $0.hasSuffix(".json") }
            .sorted() ?? []
    }()

    private static var fixtureDirectory: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../../GestoCore/Tests/GestoCoreTests/Fixtures")
            .standardized.path
    }

    private func draw(_ points: [(x: Double, y: Double)], into drawing: inout GestureDrawing) -> GestureDrawing.Update {
        guard let first = points.first else { return .none }
        _ = drawing.handle(.began, x: first.x, y: first.y)
        for point in points.dropFirst() {
            _ = drawing.handle(.moved, x: point.x, y: point.y)
        }
        return drawing.handle(.ended, x: points[points.count - 1].x, y: points[points.count - 1].y)
    }

    @Test func thereAreRecordedStrokes() {
        #expect(!Self.fixtureNames.isEmpty)
    }

    @Test(arguments: GestureDrawingTests.fixtureNames)
    func aRecordedStrokeGivesTheGestureOfTheRecognizer(name: String) throws {
        let data = try #require(FileManager.default.contents(atPath: Self.fixtureDirectory + "/" + name))
        let fixture = try GestureFixture.decoded(from: data)
        let expected = GestureRecognizer.recognize(fixture.points, configuration: configuration)
        var drawing = GestureDrawing(configuration: configuration)
        let result = draw(fixture.points.map { ($0.x, $0.y) }, into: &drawing)
        if expected.isEmpty {
            #expect(result == .finished(.click))
        } else {
            #expect(result == .finished(.gesture(expected)))
        }
    }

    @Test func directionsAppearWhileDrawing() {
        var drawing = GestureDrawing(configuration: configuration)
        _ = drawing.handle(.began, x: 0, y: 0)
        #expect(drawing.handle(.moved, x: 60, y: 0) == .directions(Gesture(.right)))
        #expect(drawing.handle(.moved, x: 61, y: 0) == .none)
        #expect(drawing.handle(.moved, x: 61, y: 60) == .directions(Gesture(.right, .down)))
    }

    @Test func aClickIsNoGesture() {
        var drawing = GestureDrawing(configuration: configuration)
        #expect(draw([(10, 10), (12, 11)], into: &drawing) == .finished(.click))
    }

    @Test func tooManyDirectionsAreAnOverflow() {
        var points: [(x: Double, y: Double)] = [(0, 0)]
        for step in 1...(RecognizerConfiguration.defaultMaximumDirections + 2) {
            let last = points[points.count - 1]
            points.append(step.isMultiple(of: 2) ? (last.x, last.y + 60) : (last.x + 60, last.y))
        }
        var drawing = GestureDrawing(configuration: configuration)
        #expect(draw(points, into: &drawing) == .finished(.overflow))
    }

    @Test func theSecondStrokeStartsEmpty() {
        var drawing = GestureDrawing(configuration: configuration)
        _ = draw([(0, 0), (80, 0)], into: &drawing)
        _ = drawing.handle(.began, x: 0, y: 0)
        #expect(drawing.handle(.moved, x: 0, y: 60) == .directions(Gesture(.down)))
    }

    @Test func aCancelledStrokeDeliversNothing() {
        var drawing = GestureDrawing(configuration: configuration)
        _ = drawing.handle(.began, x: 0, y: 0)
        _ = drawing.handle(.moved, x: 80, y: 0)
        #expect(drawing.handle(.cancelled, x: 80, y: 0) == .none)
        #expect(drawing.handle(.ended, x: 80, y: 0) == .none)
    }

    @Test func anEndWithoutABeginningIsIgnored() {
        var drawing = GestureDrawing(configuration: configuration)
        #expect(drawing.handle(.ended, x: 5, y: 5) == .none)
    }

    @Test func pointsThatAreNotFiniteAreIgnored() {
        var drawing = GestureDrawing(configuration: configuration)
        #expect(drawing.handle(.began, x: .nan, y: 0) == .none)
        _ = drawing.handle(.began, x: 0, y: 0)
        #expect(drawing.handle(.moved, x: .infinity, y: 0) == .none)
        #expect(drawing.handle(.moved, x: 80, y: 0) == .directions(Gesture(.right)))
    }
}
