/// What the function menu shows for a profile (issues #318, #324). Built once per menu open, never per event.
public struct FunctionMenuContent: Sendable, Equatable {
    /// Never empty, at most `FunctionMenuEntry.maximumCount`.
    public let entries: [FunctionMenuEntry]

    /// `nil`: no profile, an explicit empty `menu`, or no `menu` and no custom shortcut in the active bindings.
    /// A valid `menu` section decides alone; without one, the custom shortcuts of `bindings` are the menu.
    public init?(profile: ActionProfile?) {
        guard let profile else { return nil }
        if let menu = profile.menu {
            let capped = Array(menu.prefix(FunctionMenuEntry.maximumCount))
            guard !capped.isEmpty else { return nil }
            entries = capped
            return
        }
        // Fallback (issue #324): custom shortcuts only, in hint order, without icons, one per title and shortcut.
        // Templates and unbound gestures are not in `bindings`, so they never appear.
        var seen = Set<FunctionMenuEntry>()
        var fallback: [FunctionMenuEntry] = []
        for pair in profile.bindings.actions.sorted(by: { Gesture.precedesInHints($0.key, $1.key) }) {
            guard case .custom(let custom) = pair.value else { continue }
            let title = FunctionMenuEntry.sanitizedTitle(custom.title)
            guard !title.isEmpty else { continue }
            let entry = FunctionMenuEntry(title: title, icon: nil, keys: custom.keys)
            guard seen.insert(entry).inserted else { continue }
            fallback.append(entry)
            if fallback.count == FunctionMenuEntry.maximumCount { break }
        }
        guard !fallback.isEmpty else { return nil }
        entries = fallback
    }
}
