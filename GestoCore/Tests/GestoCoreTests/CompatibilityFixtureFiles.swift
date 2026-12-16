import Foundation
@testable import GestoCore

/// Loader for the frozen files in `CompatibilityFixtures/` (issue #270). Files there are written
/// by earlier releases and are never edited, only added (see dev-docs/public-interface.md).
enum CompatibilityFixtureFiles {
    /// The bundled `CompatibilityFixtures` directory.
    static func directory() throws -> URL {
        guard let url = Bundle.module.url(forResource: "CompatibilityFixtures", withExtension: nil) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return url
    }

    /// Contents of `relativePath` below the directory, e.g. "settings/settings-v0.7.0.json".
    static func data(_ relativePath: String) throws -> Data {
        try Data(contentsOf: directory().appendingPathComponent(relativePath))
    }

    /// UTF-8 text of `relativePath`.
    static func text(_ relativePath: String) throws -> String {
        String(decoding: try data(relativePath), as: UTF8.self)
    }

    /// `*.json` files directly in `relativeDirectory`, sorted by name, as `ProfileFile`.
    static func profileFiles(in relativeDirectory: String) throws -> [ProfileFile] {
        try jsonFiles(in: directory().appendingPathComponent(relativeDirectory))
    }

    /// Repository root, 4 levels above this file (`GestoCore/Tests/GestoCoreTests/<file>`).
    static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    /// `*.json` files in a repository directory (e.g. "Profiles"), sorted by name.
    static func repositoryProfileFiles(in relativeDirectory: String) throws -> [ProfileFile] {
        try jsonFiles(in: repositoryRoot.appendingPathComponent(relativeDirectory))
    }

    /// Lines of a snapshot without lines starting with "#" and without trailing empty lines.
    static func snapshotLines(_ text: String) -> [String] {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { !$0.hasPrefix("#") }
        while lines.last == "" {
            lines.removeLast()
        }
        return lines
    }

    /// Lines of section `[name]` (up to the next line starting with "[" or the end), comments removed.
    /// `nil` if the header is missing.
    static func snapshotSection(_ name: String, in text: String) -> [String]? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let start = lines.firstIndex(of: "[\(name)]") else { return nil }
        var body: [String] = []
        for line in lines[(start + 1)...] {
            if line.hasPrefix("[") { break }
            body.append(line)
        }
        return snapshotLines(body.joined(separator: "\n"))
    }

    private static func jsonFiles(in url: URL) throws -> [ProfileFile] {
        try FileManager.default.contentsOfDirectory(atPath: url.path)
            .filter { $0.hasSuffix(".json") }
            .sorted()
            .map { name in
                ProfileFile(name: name, data: FileManager.default.contents(atPath: url.appendingPathComponent(name).path))
            }
    }
}
