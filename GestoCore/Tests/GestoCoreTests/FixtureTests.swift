import Foundation
import Testing
@testable import GestoCore

/// JSON fixture: a recorded (currently synthetic) stroke with its expected result.
struct PathFixture: Decodable, Sendable {
    let name: String
    let expected: [Direction]
    let expectedAction: GestureAction?
    let points: [GesturePoint]
}

enum FixtureError: Error {
    case missingFixtureDirectory
}

enum Fixtures {
    /// Every fixture file under Tests/GestoCoreTests/Fixtures, without extension.
    static let names = [
        "right", "left", "up", "down",
        "up_left", "up_right", "down_right", "up_down",
        "right_wobbly", "diagonal_dominant", "diagonal_ambiguous",
        "diagonal_ambiguous_vertical", "jitter", "right_pause_right", "right_hook",
    ]

    static func directory() throws -> URL {
        guard let url = Bundle.module.url(forResource: "Fixtures", withExtension: nil) else {
            throw FixtureError.missingFixtureDirectory
        }
        return url
    }

    static func load(_ name: String) throws -> PathFixture {
        let url = try directory().appendingPathComponent("\(name).json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(PathFixture.self, from: data)
    }
}

@Suite("Path fixtures")
struct FixtureTests {
    @Test func fixtureDirectoryMatchesKnownNames() throws {
        let files = try FileManager.default
            .contentsOfDirectory(at: Fixtures.directory(), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { $0.deletingPathExtension().lastPathComponent }
        #expect(files.count >= 10)
        #expect(Set(files) == Set(Fixtures.names))
    }

    @Test(arguments: Fixtures.names)
    func recognizesExpectedDirections(name: String) throws {
        let fixture = try Fixtures.load(name)
        #expect(fixture.name == name)
        #expect(fixture.points.count >= 2)
        let gesture = GestureRecognizer.recognize(fixture.points)
        #expect(gesture.directions == fixture.expected)
    }

    @Test(arguments: Fixtures.names)
    func resolvesExpectedAction(name: String) throws {
        let fixture = try Fixtures.load(name)
        let gesture = GestureRecognizer.recognize(fixture.points)
        #expect(ActionMap.globalDefaults.action(for: gesture) == fixture.expectedAction)
    }
}
