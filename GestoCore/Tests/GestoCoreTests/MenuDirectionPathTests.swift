import Foundation
import Testing
@testable import GestoCore

/// Deterministic menu paths generated in test code. Real menu recordings do not exist yet (#24).
@Suite("Menu direction paths")
struct MenuDirectionPathTests {
    typealias Change = (angle: Int, direction: MenuDirection)

    /// Points on a circle of radius 100 around (0, 0), one per degree from 0 to `endDegrees`
    /// (counter-clockwise for positive, clockwise for negative values), starting at the origin.
    func sweep(to endDegrees: Int) -> [GesturePoint] {
        let step = endDegrees >= 0 ? 1 : -1
        var points = [GesturePoint(x: 0, y: 0, timestamp: 0)]
        for (index, degrees) in stride(from: 0, through: endDegrees, by: step).enumerated() {
            let radians = Double(degrees) * Double.pi / 180
            points.append(GesturePoint(
                x: 100 * cos(radians),
                y: -100 * sin(radians),
                timestamp: Double(index + 1) * 0.008
            ))
        }
        return points
    }

    /// Feeds every point after the first through the classifier, passing the previous result.
    func selections(
        along points: [GesturePoint],
        classifier: MenuDirectionClassifier = MenuDirectionClassifier()
    ) -> [MenuDirection?] {
        var result: [MenuDirection?] = []
        var previous: MenuDirection?
        let origin = points[0]
        for point in points.dropFirst() {
            previous = classifier.classify(from: origin, to: point, previous: previous)
            result.append(previous)
        }
        return result
    }

    /// Index in the sweep result where each new direction first appears, as (angle, direction).
    func changes(in selections: [MenuDirection?], step: Int) -> [Change] {
        var result: [Change] = []
        var last: MenuDirection?
        for (index, selection) in selections.enumerated() {
            guard let selection, selection != last else { continue }
            result.append((angle: index * step, direction: selection))
            last = selection
        }
        return result
    }

    @Test func counterClockwiseSweepSwitchesAtBoundaryPlusTolerance() {
        let found = changes(in: selections(along: sweep(to: 360)), step: 1)
        let expected: [Change] = [
            (0, .right), (28, .upRight), (73, .up), (118, .upLeft), (163, .left),
            (208, .downLeft), (253, .down), (298, .downRight), (343, .right),
        ]
        #expect(found.map(\.direction) == expected.map(\.direction))
        for (actual, wanted) in zip(found, expected) {
            #expect(abs(actual.angle - wanted.angle) <= 1, "\(actual) vs \(wanted)")
        }
    }

    @Test func clockwiseSweepSwitchesAtBoundaryPlusTolerance() {
        let found = changes(in: selections(along: sweep(to: -360)), step: -1)
        let expected: [Change] = [
            (0, .right), (-28, .downRight), (-73, .down), (-118, .downLeft), (-163, .left),
            (-208, .upLeft), (-253, .up), (-298, .upRight), (-343, .right),
        ]
        #expect(found.map(\.direction) == expected.map(\.direction))
        for (actual, wanted) in zip(found, expected) {
            #expect(abs(actual.angle - wanted.angle) <= 1, "\(actual) vs \(wanted)")
        }
    }

    @Test func smallSwingStaysOnRight() {
        let forth = sweep(to: 25)
        let back = Array(forth.dropFirst().reversed())
        let path = forth + back
        #expect(selections(along: path).allSatisfy { $0 == .right })
    }

    @Test func largerSwingHoldsUpRightOnTheWayBackUntilTheBandEnds() {
        let forth = sweep(to: 30)
        let back = Array(forth.dropFirst().reversed())
        let found = changes(in: selections(along: forth + back), step: 1)
        #expect(found.map(\.direction) == [.right, .upRight, .right])
        // Forward switch near 28°, return switch near 17° (30 forward steps + 13 back).
        #expect(abs(found[1].angle - 28) <= 1)
        let backSelections = selections(along: forth + back)
        let returnIndex = backSelections.indices.dropFirst(31).first { backSelections[$0] == .right }
        let returnAngle = 30 - ((returnIndex ?? 0) - 30)
        #expect(abs(returnAngle - 17) <= 1)
    }

    /// Path: from (0, 0) in 10 pt steps along `first` for `firstSteps`, then along `second`.
    func corner(first: (Double, Double), firstSteps: Int, second: (Double, Double), secondSteps: Int) -> [GesturePoint] {
        var points = [GesturePoint(x: 0, y: 0, timestamp: 0)]
        var x = 0.0
        var y = 0.0
        for step in 0..<(firstSteps + secondSteps) {
            let delta = step < firstSteps ? first : second
            x += delta.0
            y += delta.1
            points.append(GesturePoint(x: x, y: y, timestamp: Double(step + 1) * 0.008))
        }
        return points
    }

    @Test func cornerRightThenDownHoldsRightUntilTheBandEnds() {
        // x = 10...100 (10 steps), then y = 10...100 (10 steps).
        let path = corner(first: (10, 0), firstSteps: 10, second: (0, 10), secondSteps: 10)
        let result = selections(along: path)
        #expect(result[0] == nil) // (10, 0): too short
        #expect(result[1] == .right) // (20, 0)
        for index in 1...14 { #expect(result[index] == .right, "index \(index)") } // up to (100, 50)
        #expect(result[15] == .downRight) // (100, 60)
        #expect(result.last! == .downRight)
    }

    @Test func cornerLeftThenUpHoldsLeftUntilTheBandEnds() {
        let path = corner(first: (-10, 0), firstSteps: 10, second: (0, -10), secondSteps: 10)
        let result = selections(along: path)
        #expect(result[0] == nil)
        for index in 1...14 { #expect(result[index] == .left, "index \(index)") } // up to (-100, -50)
        #expect(result[15] == .upLeft) // (-100, -60)
        #expect(result.last! == .upLeft)
    }

    @Test(arguments: MenuDirection.allCases)
    func wobblingRayNeverChangesDirection(target: MenuDirection) {
        let index = Double(target.slotIndex)
        // Slot index 0 = up, clockwise. Unit vector in screen coordinates.
        let radians = index * 45 * Double.pi / 180
        let ux = sin(radians)
        let uy = -cos(radians)
        // Perpendicular unit vector.
        let px = -uy
        let py = ux
        var points = [GesturePoint(x: 0, y: 0, timestamp: 0)]
        for (step, radius) in stride(from: 5.0, through: 150.0, by: 5.0).enumerated() {
            let wobble = step % 2 == 0 ? 3.0 : -3.0
            points.append(GesturePoint(
                x: ux * radius + px * wobble,
                y: uy * radius + py * wobble,
                timestamp: Double(step + 1) * 0.008
            ))
        }
        let result = selections(along: points)
        for (step, selection) in result.enumerated() {
            let radius = Double(step + 1) * 5
            if radius < 20 {
                #expect(selection == nil, "radius \(radius)")
            } else {
                #expect(selection == target, "radius \(radius)")
            }
        }
    }
}
