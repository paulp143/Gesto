extension ProfileCatalog {
    /// Enabled bindings for the help bar (issue #28): the effective bindings of `bundleIdentifier`
    /// (the profile overlaid on the globals, or the globals alone). Entries the profile defines
    /// come first, then the remaining globals; each group in hint order (fewer directions first,
    /// then ↑ < ↓ < ← < →). Disabled built-in actions are left out. At most `limit` entries;
    /// `limit <= 0` gives `[]`. Linear in the number of bindings plus a sort; called once per show.
    public func helpBarBindings(
        forBundleIdentifier bundleIdentifier: String?,
        disabledActions: Set<GestureAction>,
        limit: Int
    ) -> [GestureBinding] {
        guard limit > 0 else { return [] }
        let resolver = ActionResolver(bindings: bindings(forBundleIdentifier: bundleIdentifier), disabledActions: disabledActions)
        let all = resolver.continuations(of: .empty, limit: .max)
        // ↓→↓ only helps where a function menu would open (issue #318).
        let hasFunctionMenu = FunctionMenuContent(profile: profile(forBundleIdentifier: bundleIdentifier)) != nil
        let shown = hasFunctionMenu ? all : all.filter { $0.action != .builtIn(.appFunctionMenu) }
        let own = profile(forBundleIdentifier: bundleIdentifier)?.bindings.actions ?? [:]
        let ordered = shown.filter { own[$0.gesture] != nil } + shown.filter { own[$0.gesture] == nil }
        return Array(ordered.prefix(limit))
    }
}
