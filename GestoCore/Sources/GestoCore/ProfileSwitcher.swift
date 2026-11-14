/// Selects the profile of the active app and swaps the dispatcher's bindings (issue #12).
/// The platform layer calls `activate` on every app activation; no polling.
@MainActor
public final class ProfileSwitcher {
    public private(set) var catalog: ProfileCatalog
    /// `nil` while global bindings apply.
    public private(set) var activeProfile: ActionProfile?

    private let dispatcher: GestureActionDispatcher
    /// Lowercased bundle identifier of the active profile, `nil` for global.
    private var activeKey: String?
    /// `false` until the first `activate`, so the first call always writes the bindings.
    private var hasActivated = false
    /// Bundle identifier of the last `activate` call, also when no profile matched, so a profile
    /// created for the frontmost app takes effect at once (issue #73).
    private var activeBundleIdentifier: String?

    public init(catalog: ProfileCatalog, dispatcher: GestureActionDispatcher) {
        self.catalog = catalog
        self.dispatcher = dispatcher
    }

    /// Selects the profile for `bundleIdentifier` (`nil`: unknown app, global). Replaces
    /// `dispatcher.resolver.bindings` only if the selected profile changes; switches
    /// (`disabledActions`) stay. Returns `true` if the bindings were replaced.
    @discardableResult
    public func activate(bundleIdentifier: String?) -> Bool {
        activeBundleIdentifier = bundleIdentifier
        let profile = catalog.profile(forBundleIdentifier: bundleIdentifier)
        let key = profile?.bundleIdentifier.lowercased()
        if hasActivated && key == activeKey {
            return false
        }
        hasActivated = true
        activeKey = key
        activeProfile = profile
        dispatcher.resolver.bindings = catalog.bindings(forBundleIdentifier: bundleIdentifier)
        return true
    }

    /// Replaces the global bindings of the catalog (the user changed the global bindings):
    /// every profile is overlaid on `global` again, and the dispatcher gets the bindings of the
    /// active profile. Before the first `activate` only the catalog changes. Switches
    /// (`disabledActions`) stay. Called on settings changes, never per event.
    public func replaceGlobalBindings(_ global: ActionBindings) {
        replaceCatalog(catalog.replacingGlobal(global))
    }

    /// Replaces the whole catalog (global bindings or user profiles changed). Re-selects the profile
    /// for the last activated app and writes the dispatcher's bindings; before the first `activate`
    /// only the catalog changes. Switches (`disabledActions`) stay. Settings changes only (issue #73).
    public func replaceCatalog(_ catalog: ProfileCatalog) {
        self.catalog = catalog
        guard hasActivated else { return }
        let profile = catalog.profile(forBundleIdentifier: activeBundleIdentifier)
        activeKey = profile?.bundleIdentifier.lowercased()
        activeProfile = profile
        dispatcher.resolver.bindings = catalog.bindings(forBundleIdentifier: activeBundleIdentifier)
    }
}
