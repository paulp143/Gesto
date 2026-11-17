/// Result of loading all profile files.
public struct ProfileLoadResult: Sendable, Equatable {
    public let catalog: ProfileCatalog
    /// All errors of all files, in file order.
    public let errors: [ProfileLoadError]
}

/// Accepted profiles with their bindings already overlaid on the globals (issue #12).
public struct ProfileCatalog: Sendable, Equatable {
    /// Bindings when no profile matches.
    public let globalBindings: ActionBindings
    /// Accepted profiles in load order.
    public let profiles: [ActionProfile]

    private struct Entry: Sendable, Equatable {
        let profile: ActionProfile
        let bindings: ActionBindings
    }

    /// Key: lowercased bundle identifier.
    private let entries: [String: Entry]

    /// Builds the catalog and overlays each profile once. On duplicate bundle identifiers
    /// (case-insensitive) the first profile wins; `load` reports the others.
    public init(global: ActionMap, profiles: [ActionProfile] = []) {
        self.init(global: ActionBindings(global), profiles: profiles)
    }

    /// Same, for global bindings that are not a plain `ActionMap`: the defaults plus the user's
    /// system function gestures (issue #25).
    public init(global globalBindings: ActionBindings, profiles: [ActionProfile] = []) {
        var entries: [String: Entry] = [:]
        var accepted: [ActionProfile] = []
        for profile in profiles {
            let key = profile.bundleIdentifier.lowercased()
            guard entries[key] == nil else { continue }
            entries[key] = Entry(
                profile: profile,
                bindings: globalBindings.overlaid(with: profile.bindings).removing(profile.unbound)
            )
            accepted.append(profile)
        }
        self.globalBindings = globalBindings
        self.profiles = accepted
        self.entries = entries
    }

    /// Bundled profiles first, then the user's (issue #73). `bundled` = effective bundled profiles
    /// (diff applied, switched-off ones absent, issue #74); `user` never contains bundled ids. First wins
    /// stays as a safety net.
    public init(global globalBindings: ActionBindings, bundled: [ActionProfile], user: [ActionProfile]) {
        self.init(global: globalBindings, profiles: bundled + user)
    }

    /// The same profiles overlaid on new global bindings, e.g. after the user changed a system
    /// function gesture. Rebuilds every profile once; call it on settings changes, never per event.
    public func replacingGlobal(_ global: ActionBindings) -> ProfileCatalog {
        ProfileCatalog(global: global, profiles: profiles)
    }

    /// Decodes `files` in the given order, skips rejected files and duplicate bundle identifiers,
    /// and collects every error.
    public static func load(
        _ files: [ProfileFile],
        global: ActionMap,
        maximumDirections: Int = RecognizerConfiguration.defaultMaximumDirections
    ) -> ProfileLoadResult {
        var accepted: [ActionProfile] = []
        var owners: [String: String] = [:]
        var errors: [ProfileLoadError] = []
        for file in files {
            guard let data = file.data else {
                errors.append(ProfileLoadError(source: file.name, reason: .unreadableFile))
                continue
            }
            let result = ProfileDecoder.decode(data, source: file.name, maximumDirections: maximumDirections)
            errors += result.errors
            guard let profile = result.profile else { continue }
            let key = profile.bundleIdentifier.lowercased()
            if let owner = owners[key] {
                errors.append(ProfileLoadError(
                    source: file.name,
                    reason: .duplicateBundleIdentifier(firstSource: owner)
                ))
            } else {
                owners[key] = file.name
                accepted.append(profile)
            }
        }
        return ProfileLoadResult(
            catalog: ProfileCatalog(global: global, profiles: accepted),
            errors: errors
        )
    }

    /// Matching profile (case-insensitive) or `nil`. `nil` input gives `nil`.
    public func profile(forBundleIdentifier bundleIdentifier: String?) -> ActionProfile? {
        guard let bundleIdentifier else { return nil }
        return entries[bundleIdentifier.lowercased()]?.profile
    }

    /// Overlaid bindings of the matching profile, else `globalBindings`.
    public func bindings(forBundleIdentifier bundleIdentifier: String?) -> ActionBindings {
        guard let bundleIdentifier, let entry = entries[bundleIdentifier.lowercased()] else {
            return globalBindings
        }
        return entry.bindings
    }
}
