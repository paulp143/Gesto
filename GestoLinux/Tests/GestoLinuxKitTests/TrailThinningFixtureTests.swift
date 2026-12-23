import Foundation
import GestoCore
import Testing

/// The thinning of the core, checked against `Tests/Fixtures/trail-thinning.json`, which the GNOME extension reads
/// too, so both keep the same points of a long stroke.
@Suite("Trail thinning fixtures")
struct TrailThinningFixtureTests {
    struct Case: Decodable {
        let name: String
        let capacity: Int
        let points, kept: [[Double]]
    }

    private static let cases: [Case] = {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/trail-thinning.json")
        struct File: Decodable { let cases: [Case] }
        return (try? JSONDecoder().decode(File.self, from: Data(contentsOf: url)))?.cases ?? []
    }()

    @Test func thereAreCases() {
        #expect(Self.cases.count >= 5)
    }

    @Test func theCoreKeepsTheExpectedPoints() {
        for entry in Self.cases {
            var trail = StrokeTrail(maximumPoints: entry.capacity)
            for point in entry.points {
                trail.append(GesturePoint(x: point[0], y: point[1], timestamp: 0))
            }
            #expect(trail.points.map { [$0.x, $0.y] } == entry.kept, "\(entry.name)")
        }
    }
}
