import Foundation
import Testing
@testable import GestoCore

/// Straight-leg polyline sampled every 8 ms, starting at `startTime`, with an offset applied.
private func points(
    _ waypoints: [(Double, Double)], steps: Int = 30, offset: (Double, Double) = (0, 0), startTime: Double = 0
) -> [GesturePoint] {
    var result: [GesturePoint] = []
    for leg in 0..<(waypoints.count - 1) {
        let (ax, ay) = waypoints[leg]
        let (bx, by) = waypoints[leg + 1]
        for step in 0..<steps {
            let t = Double(step) / Double(steps)
            result.append(GesturePoint(
                x: ax + (bx - ax) * t + offset.0,
                y: ay + (by - ay) * t + offset.1,
                timestamp: startTime + Double(result.count) * 0.008
            ))
        }
    }
    let (lx, ly) = waypoints[waypoints.count - 1]
    result.append(GesturePoint(x: lx + offset.0, y: ly + offset.1, timestamp: startTime + Double(result.count) * 0.008))
    return result
}

@Suite("Gesture fixture")
struct GestureFixtureTests {
    @Test func anonymizedMovesBoundingBoxMinimumToOrigin() {
        let result = GestureFixture.anonymized([
            GesturePoint(x: 500, y: 800, timestamp: 0),
            GesturePoint(x: 700, y: 600, timestamp: 0.008),
        ])
        #expect(result == [
            GesturePoint(x: 0, y: 200, timestamp: 0),
            GesturePoint(x: 200, y: 0, timestamp: 0.008),
        ])
    }

    @Test func anonymizedMakesTimestampsRelativeToFirstPoint() {
        let result = GestureFixture.anonymized([
            GesturePoint(x: 0, y: 0, timestamp: 12345.678),
            GesturePoint(x: 1, y: 0, timestamp: 12345.686),
            GesturePoint(x: 2, y: 0, timestamp: 12345.694),
        ])
        #expect(result.map(\.timestamp) == [0, 0.008, 0.016])
    }

    @Test func anonymizedRoundsCoordinatesToTwoAndTimestampsToThreePlaces() {
        let result = GestureFixture.anonymized([
            GesturePoint(x: 10.123456, y: 20.987654, timestamp: 1.0),
            GesturePoint(x: 0, y: 0, timestamp: 1.0123456),
        ])
        #expect(result == [
            GesturePoint(x: 10.12, y: 20.99, timestamp: 0),
            GesturePoint(x: 0, y: 0, timestamp: 0.012),
        ])
    }

    @Test func anonymizedDropsNonFinitePoints() {
        let result = GestureFixture.anonymized([
            GesturePoint(x: 10, y: 10, timestamp: 0),
            GesturePoint(x: .nan, y: 20, timestamp: 0.008),
            GesturePoint(x: 30, y: .infinity, timestamp: 0.016),
            GesturePoint(x: 40, y: 40, timestamp: 0.024),
        ])
        #expect(result == [
            GesturePoint(x: 0, y: 0, timestamp: 0),
            GesturePoint(x: 30, y: 30, timestamp: 0.024),
        ])
    }

    @Test func anonymizedNeverProducesNegativeZero() throws {
        let result = GestureFixture.anonymized([
            GesturePoint(x: 5, y: 5, timestamp: 10.0),
            GesturePoint(x: 5.001, y: 5.001, timestamp: 9.9999),
        ])
        for point in result {
            #expect(point.x.sign == .plus)
            #expect(point.y.sign == .plus)
            #expect(point.timestamp.sign == .plus)
        }
        let fixture = GestureFixture(name: "t", expected: [], expectedAction: nil, points: result)
        let json = String(decoding: try fixture.encodedJSON(), as: UTF8.self)
        #expect(!json.contains("-0"))
    }

    @Test func anonymizedEmptyInputGivesEmptyOutput() {
        #expect(GestureFixture.anonymized([]).isEmpty)
    }

    @Test func recordedInitPrefillsExpectedAndAction() {
        let raw = points([(3300, 2300), (3300, 2150), (3150, 2150)], offset: (0, 0), startTime: 5000)
        let fixture = GestureFixture(name: "recording_001", recordedPoints: raw)
        #expect(fixture.expected == [.up, .left])
        #expect(fixture.expectedAction == .undo)
    }

    @Test func recordedInitOmitsNilExpectedAction() throws {
        let raw = points([(2100, 1500), (2100, 1700)], startTime: 5000)
        let fixture = GestureFixture(name: "recording_001", recordedPoints: raw)
        #expect(fixture.expected == [.down])
        #expect(fixture.expectedAction == nil)
        let json = String(decoding: try fixture.encodedJSON(), as: UTF8.self)
        #expect(!json.contains("expectedAction"))
    }

    @Test func recordedRightStrokeExpectsForward() throws {
        let raw = points([(2100, 1500), (2300, 1500)], startTime: 5000)
        let fixture = GestureFixture(name: "recording_001", recordedPoints: raw)
        #expect(fixture.expected == [.right])
        #expect(fixture.expectedAction == .forward)
        let json = String(decoding: try fixture.encodedJSON(), as: UTF8.self)
        #expect(json.contains(#""expectedAction" : "forward""#))
    }

    @Test func recordedFixtureIsSelfConsistent() {
        let raw = points([(3000, 2000), (3000, 2200), (3200, 2200)], startTime: 123.456)
        let fixture = GestureFixture(name: "recording_001", recordedPoints: raw)
        #expect(GestureRecognizer.recognize(fixture.points).directions == fixture.expected)
    }

    @Test func encodeDecodeRoundTrip() throws {
        let raw = points([(3000, 2000), (3000, 2200), (3200, 2200)], startTime: 123.456)
        let fixture = GestureFixture(name: "recording_001", recordedPoints: raw)
        #expect(try GestureFixture.decoded(from: fixture.encodedJSON()) == fixture)
    }
}
