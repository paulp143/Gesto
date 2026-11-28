import Foundation
import Testing
@testable import GestoCore

// JSON fixtures (synthetic or recorded strokes with their expected result) are decoded as
// `GestureFixture`, the format shared with the recorder.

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
        "left_right", "left_short_return", "left_overshoot_return", "left_right_short_up", "right_left",
    ]

    static func directory() throws -> URL {
        guard let url = Bundle.module.url(forResource: "Fixtures", withExtension: nil) else {
            throw FixtureError.missingFixtureDirectory
        }
        return url
    }

    /// Raw bytes of the fixture file `name`.
    static func data(_ name: String) throws -> Data {
        let url = try directory().appendingPathComponent("\(name).json")
        return try Data(contentsOf: url)
    }

    static func load(_ name: String) throws -> GestureFixture {
        try GestureFixture.decoded(from: data(name))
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

    /// Guards the shared format: re-encoding a committed fixture reproduces its bytes exactly.
    @Test(arguments: Fixtures.names)
    func reencodingMatchesCommittedBytes(name: String) throws {
        let data = try Fixtures.data(name)
        let fixture = try GestureFixture.decoded(from: data)
        #expect(try fixture.encodedJSON() == data)
    }

    @Test(arguments: Fixtures.names)
    func resolvesExpectedAction(name: String) throws {
        let fixture = try Fixtures.load(name)
        let gesture = GestureRecognizer.recognize(fixture.points)
        #expect(ActionMap.globalDefaults.action(for: gesture) == fixture.expectedAction)
    }
}
