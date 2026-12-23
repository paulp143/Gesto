import Foundation

/// What `createAppProfile` did (issue #347).
public enum AppProfileCreation: Equatable, Sendable {
    case created(bundleIdentifier: String)
    /// A deleted bundled profile came back with its default.
    case restored(bundleIdentifier: String)
    case alreadyExists(bundleIdentifier: String)
    /// The app cannot be stored (see `StoredAppProfile`).
    case rejected
}

/// One own binding of an app profile, for lists (issue #73).
public struct AppProfileBindingEntry: Equatable, Sendable {
    public let gesture: Gesture
    public let reference: ActionReference

    public init(gesture: Gesture, reference: ActionReference) {
        self.gesture = gesture
        self.reference = reference
    }
}

extension GestoSettings {
    /// The stored profile for `bundleIdentifier`, compared case-insensitively.
    public func appProfile(forBundleIdentifier bundleIdentifier: String) -> StoredAppProfile? {
        appProfiles.first { $0.key == bundleIdentifier.lowercased() }
    }

    /// Adds an empty profile named `app.name` (issue #73). Returns `false` and changes nothing if
    /// the app already has a stored profile or its id is in `reservedBundleIdentifiers` (bundled
    /// profiles), both compared case-insensitively. Settings changes only.
    @discardableResult
    public mutating func addAppProfile(_ app: LauncherApp, reservedBundleIdentifiers: [String]) -> Bool {
        let key = app.bundleIdentifier.lowercased()
        guard appProfile(forBundleIdentifier: app.bundleIdentifier)?.isDeleted != false,
              !reservedBundleIdentifiers.contains(where: { $0.lowercased() == key }),
              let profile = StoredAppProfile(bundleIdentifier: app.bundleIdentifier, name: app.name)
        else { return false }
        // A deleted entry left behind by a profile that is gone is replaced.
        appProfiles.removeAll { $0.key == key }
        appProfiles.append(profile)
        return true
    }

    /// Creates the profile of `app`, or brings a deleted bundled one back (issue #347). `bundled` are the profiles
    /// that come with Gesto; their ids are matched without regard to case.
    @discardableResult
    public mutating func createAppProfile(_ app: LauncherApp, bundled: [BundledProfileBase]) -> AppProfileCreation {
        if let base = bundled.first(where: { $0.key == app.bundleIdentifier.lowercased() }) {
            guard isBundledProfileDeleted(base) else { return .alreadyExists(bundleIdentifier: base.bundleIdentifier) }
            resetBundledProfile(base)
            return .restored(bundleIdentifier: base.bundleIdentifier)
        }
        if let existing = appProfile(forBundleIdentifier: app.bundleIdentifier), !existing.isDeleted {
            return .alreadyExists(bundleIdentifier: existing.bundleIdentifier)
        }
        guard addAppProfile(app, reservedBundleIdentifiers: []) else { return .rejected }
        return .created(bundleIdentifier: app.bundleIdentifier)
    }

    /// Renames the profile. `false` for an unknown profile or a name rejected by
    /// `StoredAppProfile.normalizedName`. The same name returns `true` without a change.
    /// User profiles only; bundled diffs use `BundledProfiles.swift` (issue #74).
    @discardableResult
    public mutating func renameAppProfile(bundleIdentifier: String, to name: String) -> Bool {
        guard let index = appProfileIndex(bundleIdentifier),
              let normalized = StoredAppProfile.normalizedName(name) else { return false }
        appProfiles[index].name = normalized
        return true
    }

    /// Deletes the profile. `false` for an unknown profile. User profiles only; bundled diffs use `BundledProfiles.swift` (issue #74).
    @discardableResult
    public mutating func removeAppProfile(bundleIdentifier: String) -> Bool {
        guard let index = appProfileIndex(bundleIdentifier) else { return false }
        appProfiles.remove(at: index)
        return true
    }

    /// The profile's own reference for `gesture` (`.bound` only); `nil` if unbound or no profile.
    public func appProfileReference(for gesture: Gesture, bundleIdentifier: String) -> ActionReference? {
        guard let profile = appProfile(forBundleIdentifier: bundleIdentifier),
              case .bound(let reference)? = profile.bindingOverrides[gesture] else { return nil }
        return reference
    }

    /// The profile's `.bound` entries in hint order; `[]` for an unknown profile.
    public func appProfileBindingEntries(bundleIdentifier: String) -> [AppProfileBindingEntry] {
        guard let profile = appProfile(forBundleIdentifier: bundleIdentifier) else { return [] }
        return profile.bindingOverrides
            .compactMap { gesture, override -> AppProfileBindingEntry? in
                guard case .bound(let reference) = override else { return nil }
                return AppProfileBindingEntry(gesture: gesture, reference: reference)
            }
            .sorted { Gesture.precedesInHints($0.gesture, $1.gesture) }
    }

    /// The profile's own effective bindings: unknown shortcuts are dropped, `.removed` is ignored.
    /// Used for conflict checks, never per gesture.
    public func appProfileBindings(bundleIdentifier: String) -> ActionBindings {
        var actions: [Gesture: BoundAction] = [:]
        for entry in appProfileBindingEntries(bundleIdentifier: bundleIdentifier) {
            if let action = boundAction(for: entry.reference) {
                actions[entry.gesture] = action
            }
        }
        return ActionBindings(actions)
    }

    /// Profile gestures bound to `reference`, in hint order.
    public func appProfileGestures(for reference: ActionReference, bundleIdentifier: String) -> [Gesture] {
        appProfileBindingEntries(bundleIdentifier: bundleIdentifier)
            .filter { $0.reference.matches(reference) }
            .map(\.gesture)
    }

    /// Binds `reference` to `gesture` in the profile, or deletes the entry for `nil` (never writes
    /// `.removed`). `false` and no change for an empty gesture, an unknown profile or a reference
    /// that does not resolve. A gesture bound globally is allowed: profiles override globals.
    /// User profiles only; bundled diffs use `BundledProfiles.swift` (issue #74).
    @discardableResult
    public mutating func setAppProfileBinding(
        _ reference: ActionReference?,
        for gesture: Gesture,
        bundleIdentifier: String
    ) -> Bool {
        guard !gesture.isEmpty, let index = appProfileIndex(bundleIdentifier) else { return false }
        if let reference {
            guard boundAction(for: reference) != nil else { return false }
            appProfiles[index].bindingOverrides[gesture] = .bound(reference)
        } else {
            appProfiles[index].bindingOverrides[gesture] = nil
        }
        return true
    }

    /// Moves the profile binding of `source` to `target`. `false` and no change for an unknown
    /// profile, an empty target, `target == source`, a source without a resolvable reference, or a
    /// target that is already bound in the profile (same action included). A global binding on the
    /// target does not block. User profiles only; bundled diffs use `BundledProfiles.swift` (issue #74).
    @discardableResult
    public mutating func moveAppProfileBinding(from source: Gesture, to target: Gesture, bundleIdentifier: String) -> Bool {
        guard let index = appProfileIndex(bundleIdentifier),
              !target.isEmpty, source != target,
              let reference = appProfileReference(for: source, bundleIdentifier: bundleIdentifier),
              boundAction(for: reference) != nil,
              appProfileReference(for: target, bundleIdentifier: bundleIdentifier) == nil else { return false }
        appProfiles[index].bindingOverrides[source] = nil
        appProfiles[index].bindingOverrides[target] = .bound(reference)
        return true
    }

    /// Catalog input for user profiles, skipping entries whose bundle id (case-insensitive) is in
    /// `bundled`: those are diffs of bundled profiles (issue #74).
    public func appProfileActionProfiles(excludingBundleIdentifiers bundled: [String] = []) -> [ActionProfile] {
        let excluded = Set(bundled.map { $0.lowercased() })
        return appProfiles
            .filter { !excluded.contains($0.key) && !$0.isDeleted }
            .map { profile in
                let unbound = Set(profile.bindingOverrides.compactMap { gesture, override -> Gesture? in
                    guard case .bound(let reference) = override, boundAction(for: reference) == nil else { return nil }
                    return gesture
                })
                return ActionProfile(
                    bundleIdentifier: profile.bundleIdentifier,
                    source: StoredAppProfile.source,
                    bindings: appProfileBindings(bundleIdentifier: profile.bundleIdentifier),
                    unbound: unbound
                )
            }
    }

    private func appProfileIndex(_ bundleIdentifier: String) -> Int? {
        let key = bundleIdentifier.lowercased()
        return appProfiles.firstIndex { $0.key == key }
    }
}
