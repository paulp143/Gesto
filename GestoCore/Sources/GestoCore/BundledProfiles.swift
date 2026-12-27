import Foundation

/// One row of a bundled profile (issue #74), like the global entries but with reference defaults.
public struct BundledProfileBindingEntry: Equatable, Sendable {
    public enum Origin: Equatable, Sendable {
        case standard
        case changed(default: ActionReference)
        case added
        case removed(default: ActionReference)
        /// Inactive template (issue #79); `reference` is `nil`. Activation stores `.bound(template)`.
        case template(ActionReference)
    }

    public let gesture: Gesture
    /// Effective reference; `nil` for `.removed` and `.template`.
    public let reference: ActionReference?
    public let origin: Origin

    public init(gesture: Gesture, reference: ActionReference?, origin: Origin) {
        self.gesture = gesture
        self.reference = reference
        self.origin = origin
    }
}

extension GestoSettings {
    /// Resolves `.profileShortcut` via `base.shortcuts`, everything else via `boundAction(for:)`.
    public func boundAction(for reference: ActionReference, base: BundledProfileBase) -> BoundAction? {
        if case .profileShortcut(let title) = reference {
            return base.shortcuts[title].map(BoundAction.custom)
        }
        return boundAction(for: reference)
    }

    /// `false` only if a stored entry for `base` has `isEnabled == false`. An own profile marked as a browser
    /// has no switch and is always on.
    public func isBundledProfileEnabled(_ base: BundledProfileBase) -> Bool {
        if base.isOwnProfile { return true }
        return bundledDiff(base)?.isEnabled ?? true
    }

    /// `true` if the user deleted the profile (issue #346).
    public func isBundledProfileDeleted(_ base: BundledProfileBase) -> Bool {
        bundledDiff(base)?.isDeleted ?? false
    }

    /// Deletes the bundled profile: it stays gone after a restart or an update, and its app uses the global
    /// gestures. `resetBundledProfile` brings it back.
    public mutating func deleteBundledProfile(_ base: BundledProfileBase) {
        guard !base.isOwnProfile else { return }
        guard let profile = StoredAppProfile(
            bundleIdentifier: base.bundleIdentifier, name: base.bundleIdentifier, isDeleted: true
        ) else { return }
        appProfiles.removeAll { $0.key == base.key }
        appProfiles.append(profile)
    }

    /// `true` if the profile is deleted, switched off or has at least one override. A stored entry with
    /// no override and switched on (e.g. an own profile for the same app that is still empty) is no change.
    public func bundledProfileHasChanges(_ base: BundledProfileBase) -> Bool {
        guard let diff = bundledDiff(base) else { return false }
        return diff.isDeleted || !diff.isEnabled || !diff.bindingOverrides.isEmpty
    }

    /// Override, else base; `nil` if removed or unbound.
    public func bundledProfileReference(for gesture: Gesture, base: BundledProfileBase) -> ActionReference? {
        switch bundledDiff(base)?.bindingOverrides[gesture] {
        case .bound(let ref):
            return ref
        case .removed:
            return nil
        case nil:
            return base.references[gesture]
        }
    }

    /// Every base gesture (removed and templates included) plus every `.bound` override on a
    /// non-base gesture, in hint order. A tombstone on a non-base gesture is skipped.
    public func bundledProfileEntries(_ base: BundledProfileBase) -> [BundledProfileBindingEntry] {
        var gestures = Set(base.references.keys).union(base.templateReferences.keys)
        if let overrides = bundledDiff(base)?.bindingOverrides {
            for (g, override) in overrides {
                if case .bound = override {
                    gestures.insert(g)
                }
            }
        }

        let sorted = gestures.sorted { Gesture.precedesInHints($0, $1) }
        let overrides = bundledDiff(base)?.bindingOverrides ?? [:]

        return sorted.compactMap { gesture in
            let def = base.references[gesture]
            let override = overrides[gesture]

            switch (def, override) {
            case (.some(let d), .none):
                return BundledProfileBindingEntry(gesture: gesture, reference: d, origin: .standard)
            case (.some(let d), .some(.bound(let r))):
                let origin: BundledProfileBindingEntry.Origin = r.matches(d) ? .standard : .changed(default: d)
                return BundledProfileBindingEntry(gesture: gesture, reference: r, origin: origin)
            case (.some(let d), .some(.removed)):
                return BundledProfileBindingEntry(gesture: gesture, reference: nil, origin: .removed(default: d))
            case (.none, .some(.bound(let r))):
                return BundledProfileBindingEntry(gesture: gesture, reference: r, origin: .added)
            case (.none, .some(.removed)), (.none, .none):
                if let template = base.templateReferences[gesture] {
                    return BundledProfileBindingEntry(gesture: gesture, reference: nil, origin: .template(template))
                }
                return nil
            }
        }
    }

    /// Base + diff, unresolvable references dropped, ignoring `isEnabled`. For conflict checks.
    public func bundledProfileBindings(_ base: BundledProfileBase) -> ActionBindings {
        let entries = bundledProfileEntries(base)
        let pairs = entries.compactMap { entry -> (Gesture, BoundAction)? in
            guard let ref = entry.reference, let action = boundAction(for: ref, base: base) else { return nil }
            return (entry.gesture, action)
        }
        return ActionBindings(Dictionary(pairs, uniquingKeysWith: { first, _ in first }))
    }

    /// Gestures whose effective reference matches `reference`, hint order.
    public func bundledProfileGestures(for reference: ActionReference, base: BundledProfileBase) -> [Gesture] {
        bundledProfileEntries(base)
            .filter { $0.reference?.matches(reference) == true }
            .map(\.gesture)
    }

    /// Effective profile for the catalog (`source` = `base.profile.source`); `nil` while switched off.
    /// Unresolvable bound references (e.g. a renamed shortcut title or deleted user shortcut) stay
    /// unbound so they block any global fallback rather than triggering the global action.
    public func bundledActionProfile(_ base: BundledProfileBase) -> ActionProfile? {
        guard isBundledProfileEnabled(base) else { return nil }
        let unbound = Set(bundledProfileEntries(base).compactMap { entry -> Gesture? in
            guard let ref = entry.reference, boundAction(for: ref, base: base) == nil else { return nil }
            return entry.gesture
        })
        return ActionProfile(
            bundleIdentifier: base.bundleIdentifier,
            source: base.profile.source,
            bindings: bundledProfileBindings(base),
            unbound: unbound,
            menu: base.profile.menu
        )
    }

    /// Effective bundled profiles (diff applied, switched-off ones absent), then user profiles
    /// without bundled ids (issue #74). Own profiles marked as browsers (1.7.0) count as bundled profiles over
    /// `browserTemplate`, unless a shipped profile of the same app exists. Settings changes only, never per gesture.
    public func profileCatalog(global: ActionBindings, bundled: [BundledProfileBase], browserTemplate: BrowserTemplate) -> ProfileCatalog {
        let shippedKeys = Set(bundled.map(\.key))
        let markedBases = appProfiles.compactMap { profile -> BundledProfileBase? in
            guard !shippedKeys.contains(profile.key) else { return nil }
            return ownBrowserBase(forBundleIdentifier: profile.bundleIdentifier, template: browserTemplate)
        }
        let bases = bundled + markedBases
        return ProfileCatalog(
            global: global,
            bundled: bases.compactMap { bundledActionProfile($0) },
            user: appProfileActionProfiles(excludingBundleIdentifiers: bases.map(\.bundleIdentifier))
        )
    }

    /// The base of the own profile of `bundleIdentifier` if it is marked as a browser: the template's gestures,
    /// with the profile's own gestures as diff. `nil` if there is no such profile, it is deleted or not marked.
    /// A shipped profile of the same app takes precedence; callers check that first.
    public func ownBrowserBase(forBundleIdentifier bundleIdentifier: String, template: BrowserTemplate) -> BundledProfileBase? {
        guard let stored = appProfile(forBundleIdentifier: bundleIdentifier), stored.isBrowser, !stored.isDeleted else {
            return nil
        }
        return BundledProfileBase(
            ActionProfile(
                bundleIdentifier: stored.bundleIdentifier,
                source: StoredAppProfile.source,
                bindings: template.bindings,
                templates: template.templates,
                menu: template.menu
            ),
            isOwnProfile: true
        )
    }

    /// Marks or unmarks the own profile of `bundleIdentifier` as a browser (1.7.0). Switching removes the
    /// removed gestures and the template's shortcut references, in both directions, so no dead reference stays
    /// that only the template could resolve. Own gestures stay. `false` for an unknown or deleted profile.
    @discardableResult
    public mutating func setAppProfileIsBrowser(_ isBrowser: Bool, bundleIdentifier: String) -> Bool {
        guard let index = appProfiles.firstIndex(where: { $0.key == bundleIdentifier.lowercased() }),
              !appProfiles[index].isDeleted else { return false }
        guard appProfiles[index].isBrowser != isBrowser else { return true }
        appProfiles[index].isBrowser = isBrowser
        appProfiles[index].bindingOverrides = appProfiles[index].bindingOverrides.filter { entry in
            switch entry.value {
            case .removed: false
            case .bound(.profileShortcut): false
            case .bound: true
            }
        }
        return true
    }

    /// `false` for an own base whose profile was deleted or unmarked after the base was read, so a stale
    /// base cannot write into a profile it no longer describes.
    private func isCurrentBase(_ base: BundledProfileBase) -> Bool {
        guard base.isOwnProfile else { return true }
        guard let stored = appProfile(forBundleIdentifier: base.bundleIdentifier) else { return false }
        return stored.isBrowser && !stored.isDeleted
    }

    /// Binds/removes like `setGlobalBinding`, normalized against `base`. `false` and no change for an
    /// empty gesture or a non-nil reference for which `boundAction(for:base:)` is `nil`.
    @discardableResult
    public mutating func setBundledProfileBinding(
        _ reference: ActionReference?,
        for gesture: Gesture,
        base: BundledProfileBase
    ) -> Bool {
        guard !gesture.isEmpty, !isBundledProfileDeleted(base), isCurrentBase(base) else { return false }
        if let reference {
            guard boundAction(for: reference, base: base) != nil else { return false }
        }

        var overrides = bundledDiff(base)?.bindingOverrides ?? [:]
        if let reference {
            overrides[gesture] = .bound(reference)
        } else {
            overrides[gesture] = base.references[gesture] != nil ? .removed : nil
        }

        writeBundledDiff(overrides, isEnabled: isBundledProfileEnabled(base), base: base)
        return true
    }

    /// Activates the inactive template of `gesture` (issue #79). `false` and no change if `gesture`
    /// has no template or already has an effective profile reference.
    @discardableResult
    public mutating func activateBundledTemplate(for gesture: Gesture, base: BundledProfileBase) -> Bool {
        guard let template = base.templateReferences[gesture],
              bundledProfileReference(for: gesture, base: base) == nil else {
            return false
        }
        return setBundledProfileBinding(template, for: gesture, base: base)
    }

    /// Drops the override of `gesture`: a default returns, an added gesture disappears.
    public mutating func resetBundledProfileBinding(for gesture: Gesture, base: BundledProfileBase) {
        guard isCurrentBase(base) else { return }
        var overrides = bundledDiff(base)?.bindingOverrides ?? [:]
        overrides[gesture] = nil
        writeBundledDiff(overrides, isEnabled: isBundledProfileEnabled(base), base: base)
    }

    /// Same rules as `moveGlobalBinding` against `bundledProfileReference`. `false` and no change for
    /// an empty target, target == source, a source without a resolvable reference, or a target with
    /// any profile reference (same action included). A global binding on the target does not block.
    @discardableResult
    public mutating func moveBundledProfileBinding(
        from source: Gesture,
        to target: Gesture,
        base: BundledProfileBase
    ) -> Bool {
        guard !target.isEmpty, source != target, !isBundledProfileDeleted(base), isCurrentBase(base) else { return false }
        guard let ref = bundledProfileReference(for: source, base: base),
              boundAction(for: ref, base: base) != nil else { return false }
        guard bundledProfileReference(for: target, base: base) == nil else { return false }

        setBundledProfileBinding(nil, for: source, base: base)
        setBundledProfileBinding(ref, for: target, base: base)
        return true
    }

    /// Switches the bundled profile on or off; overrides stay.
    public mutating func setBundledProfileEnabled(_ enabled: Bool, base: BundledProfileBase) {
        guard !base.isOwnProfile else { return }
        let current = bundledDiff(base)?.bindingOverrides ?? [:]
        writeBundledDiff(current, isEnabled: enabled, base: base)
    }

    /// Factory reset: removes the stored entry (all gesture changes gone, switched on).
    public mutating func resetBundledProfile(_ base: BundledProfileBase) {
        guard !base.isOwnProfile else { return }
        appProfiles.removeAll { $0.key == base.key }
    }

    private func bundledDiff(_ base: BundledProfileBase) -> StoredAppProfile? {
        appProfile(forBundleIdentifier: base.bundleIdentifier)
    }

    private mutating func writeBundledDiff(
        _ overrides: [Gesture: BindingOverride],
        isEnabled: Bool,
        base: BundledProfileBase
    ) {
        var normalized: [Gesture: BindingOverride] = [:]
        for (gesture, override) in overrides where !gesture.isEmpty {
            switch override {
            case .bound(let ref):
                if !ref.matches(base.references[gesture]) {
                    normalized[gesture] = override
                }
            case .removed:
                if base.references[gesture] != nil {
                    normalized[gesture] = .removed
                }
            }
        }

        let index = appProfiles.firstIndex { $0.key == base.key }
        if base.isOwnProfile {
            // The stored entry is the user's own profile: its gestures change, but it is never created or removed here.
            if let index { appProfiles[index].bindingOverrides = normalized }
            return
        }
        if let index, appProfiles[index].isDeleted {
            // Switching a deleted profile on restores it; anything else leaves it deleted.
            if isEnabled { appProfiles.remove(at: index) }
            return
        }
        if normalized.isEmpty && isEnabled {
            if let index {
                appProfiles.remove(at: index)
            }
            return
        }

        if let index {
            appProfiles[index].bindingOverrides = normalized
            appProfiles[index].isEnabled = isEnabled
        } else {
            guard let profile = StoredAppProfile(
                bundleIdentifier: base.bundleIdentifier,
                name: base.bundleIdentifier,
                bindingOverrides: normalized,
                isEnabled: isEnabled
            ) else { return }
            appProfiles.append(profile)
        }
    }
}
