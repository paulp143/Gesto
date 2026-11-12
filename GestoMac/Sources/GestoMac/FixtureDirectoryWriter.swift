#if DEBUG
import Foundation
import GestoCore

/// Failure while exporting recordings. `writtenFiles` lists files written before the failure;
/// they are kept, nothing is deleted.
struct FixtureExportError: Error {
    let writtenFiles: [URL]
    let underlying: any Error
}

/// Writes recorded strokes as anonymized fixture JSON files, one file per stroke (issue #8).
enum FixtureDirectoryWriter {
    /// Lists `*.json` in `directory`, picks names via `FixtureFileNaming`, encodes each stroke
    /// with `GestureFixture(name:recordedPoints:)` and writes it with `.withoutOverwriting`.
    /// Stops at the first failure. Returns the written URLs in stroke order.
    static func write(
        _ strokes: [[GesturePoint]],
        to directory: URL,
        configuration: RecognizerConfiguration = .default,
        actionMap: ActionMap = .globalDefaults
    ) throws(FixtureExportError) -> [URL] {
        let existing: Set<String>
        do {
            existing = Set(
                try FileManager.default
                    .contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                    .filter { $0.pathExtension.lowercased() == "json" }
                    .map { $0.deletingPathExtension().lastPathComponent }
            )
        } catch {
            throw FixtureExportError(writtenFiles: [], underlying: error)
        }
        let names = FixtureFileNaming.nextRecordingNames(count: strokes.count, existing: existing)
        var written: [URL] = []
        written.reserveCapacity(strokes.count)
        for (stroke, name) in zip(strokes, names) {
            let url = directory.appendingPathComponent(name).appendingPathExtension("json")
            do {
                let fixture = GestureFixture(
                    name: name,
                    recordedPoints: stroke,
                    configuration: configuration,
                    actionMap: actionMap
                )
                try fixture.encodedJSON().write(to: url, options: .withoutOverwriting)
                written.append(url)
            } catch {
                throw FixtureExportError(writtenFiles: written, underlying: error)
            }
        }
        return written
    }
}
#endif
