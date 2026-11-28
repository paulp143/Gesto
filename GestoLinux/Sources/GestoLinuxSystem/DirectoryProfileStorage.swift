#if os(Linux)
import Foundation
import GestoCore

/// `ProfileStorage` over directories (issue #169): `*.json` per directory, non-recursive, sorted by name;
/// directories in the given order. `ProfileCatalog.load` keeps the first profile per identifier, so the
/// user's folder comes first and wins over the bundled one.
public struct DirectoryProfileStorage: ProfileStorage, Sendable {
    public let directories: [String]

    public init(directories: [String]) {
        self.directories = directories
    }

    public func loadProfileFiles() -> [ProfileFile] {
        directories.flatMap { directory -> [ProfileFile] in
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory) else { return [] }
            return names.filter { $0.hasSuffix(".json") }.sorted().map { name in
                ProfileFile(name: name, data: FileManager.default.contents(atPath: directory + "/" + name))
            }
        }
    }
}
#endif
