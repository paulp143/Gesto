#if DEBUG
import Foundation
import GestoCore
import Testing

@Suite("Fixture directory writer")
struct FixtureDirectoryWriterTests {
    /// Right-going stroke far from the origin with a boot-style timestamp offset.
    private static func stroke() -> [GesturePoint] {
        (0...30).map { index in
            GesturePoint(x: 2000 + Double(index) * 7, y: 1500, timestamp: 5000 + Double(index) * 0.008)
        }
    }

    /// Runs `body` with a fresh temporary directory that is removed afterwards.
    private static func withTemporaryDirectory(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try body(directory)
    }

    @Test func writesOneFilePerStroke() throws {
        try Self.withTemporaryDirectory { directory in
            let urls = try FixtureDirectoryWriter.write([Self.stroke(), Self.stroke()], to: directory)
            #expect(urls.map(\.lastPathComponent) == ["recording_001.json", "recording_002.json"])
            for url in urls {
                #expect(FileManager.default.fileExists(atPath: url.path))
            }
        }
    }

    @Test func writtenFileIsAnonymizedFixture() throws {
        try Self.withTemporaryDirectory { directory in
            let urls = try FixtureDirectoryWriter.write([Self.stroke()], to: directory)
            let fixture = try GestureFixture.decoded(from: Data(contentsOf: urls[0]))
            #expect(fixture.name == "recording_001")
            #expect(fixture.points.map(\.x).min() == 0)
            #expect(fixture.points.map(\.y).min() == 0)
            #expect(fixture.points.first?.timestamp == 0)
            #expect(fixture.expected == [.right])
        }
    }

    @Test func writtenFileContainsNoRawCoordinatesOrTimestamps() throws {
        try Self.withTemporaryDirectory { directory in
            let urls = try FixtureDirectoryWriter.write([Self.stroke()], to: directory)
            let fixture = try GestureFixture.decoded(from: Data(contentsOf: urls[0]))
            #expect(fixture.points.map(\.x).max() == 210)
            #expect(fixture.points.map(\.y).max() == 0)
            #expect(fixture.points.map(\.timestamp).max() == 0.24)
            let text = try String(contentsOf: urls[0], encoding: .utf8)
            for raw in ["2000", "1500", "5000"] {
                #expect(!text.contains(raw))
            }
        }
    }

    @Test func ignoresUppercaseJsonExtensionCollision() throws {
        try Self.withTemporaryDirectory { directory in
            try Data("keep".utf8).write(to: directory.appendingPathComponent("recording_005.JSON"))
            let urls = try FixtureDirectoryWriter.write([Self.stroke()], to: directory)
            #expect(urls.map(\.lastPathComponent) == ["recording_006.json"])
        }
    }

    @Test func neverOverwritesExistingFiles() throws {
        try Self.withTemporaryDirectory { directory in
            let existing = directory.appendingPathComponent("recording_001.json")
            try Data("keep".utf8).write(to: existing)
            let urls = try FixtureDirectoryWriter.write([Self.stroke()], to: directory)
            #expect(try Data(contentsOf: existing) == Data("keep".utf8))
            #expect(urls.map(\.lastPathComponent) == ["recording_002.json"])
        }
    }

    @Test func missingDirectoryThrowsWithNoWrittenFiles() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            _ = try FixtureDirectoryWriter.write([Self.stroke()], to: missing)
            Issue.record("Expected an export error")
        } catch {
            #expect(error.writtenFiles.isEmpty)
        }
    }

    @Test func emptyStrokesWriteNothing() throws {
        try Self.withTemporaryDirectory { directory in
            let urls = try FixtureDirectoryWriter.write([], to: directory)
            #expect(urls.isEmpty)
            #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
        }
    }
}
#endif
