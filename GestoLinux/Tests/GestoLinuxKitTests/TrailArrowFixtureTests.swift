import Foundation
import GestoCore
import Testing

/// The arrow geometry of the core, checked against `Tests/Fixtures/trail-arrow.json`, which the GNOME extension
/// reads too (issue #350), so both draw the same arrow.
@Suite("Trail arrow fixtures")
struct TrailArrowFixtureTests {
    struct Arrow: Decodable {
        let heading, tip, baseLeft, baseRight: [Double]
    }

    struct Case: Decodable {
        let name: String
        let points: [[Double]]
        let lineWidth, scale: Double
        let previousHeading: [Double]?
        let arrow: Arrow?
    }

    private static let cases: [Case] = {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/trail-arrow.json")
        struct File: Decodable { let cases: [Case] }
        return (try? JSONDecoder().decode(File.self, from: Data(contentsOf: url)))?.cases ?? []
    }()

    private func close(_ point: GesturePoint, _ expected: [Double]) -> Bool {
        abs(point.x - expected[0]) < 0.001 && abs(point.y - expected[1]) < 0.001
    }

    @Test func thereAreCases() {
        #expect(Self.cases.count >= 5)
    }

    @Test func theCoreGivesTheExpectedArrow() {
        for entry in Self.cases {
            let points = entry.points.map { GesturePoint(x: $0[0], y: $0[1], timestamp: 0) }
            let previous = entry.previousHeading.map { TrailArrow.Heading(dx: $0[0], dy: $0[1]) }
            let arrow = TrailArrow(
                points: points, lineWidth: entry.lineWidth, scale: entry.scale, previousHeading: previous
            )
            guard let expected = entry.arrow else {
                #expect(arrow == nil, "\(entry.name)")
                continue
            }
            guard let arrow else {
                Issue.record("\(entry.name): no arrow")
                continue
            }
            let heading = GesturePoint(x: arrow.heading.dx, y: arrow.heading.dy, timestamp: 0)
            #expect(close(heading, expected.heading), "\(entry.name)")
            #expect(close(arrow.tip, expected.tip), "\(entry.name)")
            #expect(close(arrow.baseLeft, expected.baseLeft), "\(entry.name)")
            #expect(close(arrow.baseRight, expected.baseRight), "\(entry.name)")
        }
    }
}
