import Foundation // `trimmingCharacters`. Available on all platforms via swift-corelibs-foundation.

/// One app in the app menu. Pure data: the platform layer resolves the bundle identifier to an
/// app when it launches it, so a moved or updated app keeps working.
public struct LauncherApp: Sendable, Hashable, Codable {
    /// Longest accepted bundle identifier and longest kept display name, in characters.
    public static let maximumLength = 255

    public let bundleIdentifier: String
    /// Display name for the settings and the log. Never empty.
    public let name: String

    /// Trims both strings. Returns `nil` if the identifier is empty, longer than `maximumLength`
    /// or contains whitespace or control characters. An empty name becomes the identifier; a longer
    /// name is truncated to `maximumLength` characters.
    public init?(bundleIdentifier: String, name: String) {
        let identifier = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !identifier.isEmpty,
              identifier.count <= Self.maximumLength,
              !identifier.contains(where: { $0.isWhitespace || $0.unicodeScalars.contains { $0.properties.generalCategory == .control } })
        else { return nil }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasControl = trimmedName.unicodeScalars.contains { $0.properties.generalCategory == .control }
        self.bundleIdentifier = identifier
        self.name = (trimmedName.isEmpty || hasControl) ? identifier : String(trimmedName.prefix(Self.maximumLength))
    }

    private enum CodingKeys: String, CodingKey {
        case bundleIdentifier
        case name
    }

    /// A missing or non-string name counts as empty. An invalid identifier is a decoding error.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let identifier = try container.decode(String.self, forKey: .bundleIdentifier)
        let name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? ""
        guard let app = LauncherApp(bundleIdentifier: identifier, name: name) else {
            throw DecodingError.dataCorruptedError(
                forKey: .bundleIdentifier, in: container, debugDescription: "Invalid bundle identifier"
            )
        }
        self = app
    }
}

extension LauncherApp {
    /// Finder, the default target of ←→↑ (issue #80). The literal is valid; pinned by LauncherAppTests.
    public static let finder = LauncherApp(bundleIdentifier: "com.apple.finder", name: "Finder")!
}
