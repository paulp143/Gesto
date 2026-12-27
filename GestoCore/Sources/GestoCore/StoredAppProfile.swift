import Foundation // `trimmingCharacters`.

/// An app profile the user created in the settings (issue #73). Pure data: the app's bundle
/// identifier, a display name and the profile's bindings as a diff over its base. For profiles
/// created in the settings the base is empty; issue #74 uses the same shape over a bundled profile.
public struct StoredAppProfile: Sendable, Equatable {
    /// `ActionProfile.source` of profiles from the settings, for logs.
    public static let source = "settings"

    /// Trimmed, valid by `LauncherApp` rules.
    public let bundleIdentifier: String
    /// Trimmed, non-empty, at most `LauncherApp.maximumLength` characters.
    public internal(set) var name: String
    /// Diff over the base. Empty gestures are never stored.
    public internal(set) var bindingOverrides: [Gesture: BindingOverride]
    /// Only for bundled profiles (issue #74): `false` switches the profile off, its app then uses the
    /// global gestures. Ignored for user profiles. Default `true`; stored only when `false`.
    public internal(set) var isEnabled: Bool
    /// Only for bundled profiles (issue #346): the user deleted the profile. A deleted profile is switched off and
    /// has no bindings, so earlier versions, which ignore the marker, read it as switched off. Stored only when `true`.
    public internal(set) var isDeleted: Bool
    /// Marked as a browser (1.7.0, "Als Browser behandeln"): the app gets the browser template's gestures and
    /// lists in the "Browser" group. Stored only when `true`; ignored for deleted profiles.
    public internal(set) var isBrowser: Bool

    /// `nil` if `bundleIdentifier` is invalid (same rules as `LauncherApp`). A name rejected by
    /// `normalizedName` becomes the bundle identifier. Empty gestures are dropped.
    public init?(bundleIdentifier: String, name: String, bindingOverrides: [Gesture: BindingOverride] = [:], isEnabled: Bool = true,
                 isDeleted: Bool = false, isBrowser: Bool = false) {
        guard let app = LauncherApp(bundleIdentifier: bundleIdentifier, name: name) else { return nil }
        self.bundleIdentifier = app.bundleIdentifier
        self.name = Self.normalizedName(name) ?? app.bundleIdentifier
        self.bindingOverrides = isDeleted ? [:] : bindingOverrides.filter { !$0.key.isEmpty }
        self.isEnabled = isDeleted ? false : isEnabled
        self.isDeleted = isDeleted
        self.isBrowser = isDeleted ? false : isBrowser
    }

    /// Trimmed (whitespace and newlines) and truncated to `LauncherApp.maximumLength`.
    /// `nil` if the result is empty or contains a control character.
    public static func normalizedName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.unicodeScalars.contains(where: { $0.properties.generalCategory == .control })
        else { return nil }
        return String(trimmed.prefix(LauncherApp.maximumLength))
    }

    /// Lowercased bundle identifier, the key for case-insensitive comparison.
    public var key: String { bundleIdentifier.lowercased() }
}

/// Decodes one stored profile. `profile` is `nil` for an unusable entry: not an object, or a
/// missing, non-string or invalid bundle identifier. A missing or rejected name becomes the
/// bundle identifier; a missing or non-array `bindingOverrides` gives an empty diff.
struct LossyStoredAppProfile: Decodable {
    let profile: StoredAppProfile?

    private enum CodingKeys: String, CodingKey {
        case bundleIdentifier
        case isEnabled
        case deleted
        case browser
        case name
        case bindingOverrides
    }

    init(from decoder: any Decoder) throws {
        guard let container = try? decoder.container(keyedBy: CodingKeys.self),
              let identifier = try? container.decode(String.self, forKey: .bundleIdentifier) else {
            profile = nil
            return
        }
        let name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? ""
        let isEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .isEnabled)) ?? true
        let entries = (try? container.decodeIfPresent([LossyBindingOverrideEntry].self, forKey: .bindingOverrides)) ?? []
        let isDeleted = (try? container.decodeIfPresent(Bool.self, forKey: .deleted)) ?? false
        // An invalid value (not a boolean) reads as "not a browser", like the other optional markers.
        let isBrowser = (try? container.decodeIfPresent(Bool.self, forKey: .browser)) ?? false
        profile = StoredAppProfile(
            bundleIdentifier: identifier,
            name: name,
            bindingOverrides: BindingOverrideCoding.decode(entries),
            isEnabled: isEnabled,
            isDeleted: isDeleted,
            isBrowser: isBrowser
        )
    }
}

/// Stored form of one profile. Overrides are sorted in hint order by `BindingOverrideCoding`.
struct EncodedStoredAppProfile: Encodable, Equatable {
    let bundleIdentifier: String
    let isEnabled: Bool?
    let deleted: Bool?
    let browser: Bool?
    let name: String
    let bindingOverrides: [EncodedOverrideEntry]

    init(_ profile: StoredAppProfile) {
        bundleIdentifier = profile.bundleIdentifier
        isEnabled = profile.isEnabled && !profile.isDeleted ? nil : false
        deleted = profile.isDeleted ? true : nil
        browser = profile.isBrowser && !profile.isDeleted ? true : nil
        name = profile.name
        bindingOverrides = profile.isDeleted ? [] : BindingOverrideCoding.encodedEntries(profile.bindingOverrides)
    }
}
