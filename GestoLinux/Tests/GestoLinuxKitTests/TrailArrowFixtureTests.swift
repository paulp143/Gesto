import Foundation
import GestoCore
import Testing

/// The arrow geometry of the core, checked against `Tests/Fixtures/trail-arrow.json`, which the GNOME extension
/// reads too (issue #350), so both draw the same arrow.
@Suite("Trail arrow fixtures")
struct TrailArrowFixtureTests {
    struct Head: Decodable {
        let lineEndIndex: Int
        let lineEnd, tip, baseLeft, baseRight: [Double]
    }

    struct Case: Decodable {
        let name: String
        let points: [[Double]]
        let lineWidth, scale: Double
        let head: Head?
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
            let head = TrailArrowHead(points: points, lineWidth: entry.lineWidth, scale: entry.scale)
            guard let expected = entry.head else {
                #expect(head == nil, "\(entry.name)")
                continue
            }
            guard let head else {
                Issue.record("\(entry.name): no arrow")
                continue
            }
            #expect(head.lineEndIndex == expected.lineEndIndex, "\(entry.name)")
            #expect(close(head.lineEnd, expected.lineEnd), "\(entry.name)")
            #expect(close(head.tip, expected.tip), "\(entry.name)")
            #expect(close(head.baseLeft, expected.baseLeft), "\(entry.name)")
            #expect(close(head.baseRight, expected.baseRight), "\(entry.name)")
        }
    }
}
