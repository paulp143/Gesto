import Foundation

/// Raw profile file delivered by the platform layer.
public struct ProfileFile: Sendable, Equatable {
    /// File name including extension, e.g. "com.example.editor.json".
    public let name: String
    /// File contents; `nil` if the file could not be read (reported as `.unreadableFile`).
    public let data: Data?

    public init(name: String, data: Data?) {
        self.name = name
        self.data = data
    }
}

/// Platform seam: delivers profile files in a deterministic order (macOS: app bundle, sorted by name).
public protocol ProfileStorage {
    func loadProfileFiles() -> [ProfileFile]
}
