import Foundation

extension UserShortcut {
    /// Longest name the settings accept (issue #75). Stored longer names still load.
    public static let maximumTitleLength = 40

    /// Trimmed (whitespace and newlines) and truncated to `maximumTitleLength`.
    /// `nil` if the result is empty or contains a control character.
    public static func normalizedTitle(_ title: String) -> String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            return nil
        }
        return String(trimmed.prefix(maximumTitleLength))
    }
}

extension GestoSettings {
    /// Appends a shortcut. `nil` and no change for a rejected title or an id already in use.
    @discardableResult
    public mutating func addUserShortcut(
        title: String,
        keys: KeyCombination,
        id: String = UUID().uuidString
    ) -> UserShortcut? {
        guard let name = UserShortcut.normalizedTitle(title),
              !userShortcuts.contains(where: { $0.id == id }),
              let shortcut = UserShortcut(id: id, title: name, keys: keys) else {
            return nil
        }
        userShortcuts.append(shortcut)
        return shortcut
    }

    /// Renames the shortcut; id and keys stay, so every binding shows the new name.
    /// `false` and no change for an unknown id or a rejected title.
    @discardableResult
    public mutating func renameUserShortcut(id: String, to title: String) -> Bool {
        guard let index = userShortcuts.firstIndex(where: { $0.id == id }),
              let name = UserShortcut.normalizedTitle(title),
              let renamed = UserShortcut(id: id, title: name, keys: userShortcuts[index].keys) else {
            return false
        }
        userShortcuts[index] = renamed
        return true
    }

    /// Replaces the keys; id and title stay. `false` for an unknown id.
    @discardableResult
    public mutating func setUserShortcutKeys(_ keys: KeyCombination, forID id: String) -> Bool {
        guard let index = userShortcuts.firstIndex(where: { $0.id == id }),
              let updated = UserShortcut(id: id, title: userShortcuts[index].title, keys: keys) else {
            return false
        }
        userShortcuts[index] = updated
        return true
    }

    /// Number of stored bindings that use `.userShortcut(id)`: global overrides plus every
    /// `appProfiles` diff (user profiles and bundled diffs, switched-off ones included).
    public func userShortcutUsageCount(id: String) -> Int {
        let target = BindingOverride.bound(.userShortcut(id: id))
        let globalCount = globalBindingOverrides.values.filter { $0 == target }.count
        let profileCount = appProfiles.reduce(0) { $0 + $1.bindingOverrides.values.filter { $0 == target }.count }
        return globalCount + profileCount
    }

    /// Removes every `.bound(.userShortcut(id))` override from `globalBindingOverrides` and from
    /// every `appProfiles` entry, then the shortcut itself. Default gestures get their default
    /// back, added gestures disappear (no tombstones). An entry whose bundle identifier is in
    /// `bundledBundleIdentifiers` (case-insensitive) and that ends up with no overrides while
    /// switched on is removed, like a bundled diff write. User profiles stay even when empty.
    /// `false` and no change for an unknown id.
    @discardableResult
    public mutating func removeUserShortcut(id: String, bundledBundleIdentifiers: [String] = []) -> Bool {
        guard userShortcuts.contains(where: { $0.id == id }) else { return false }

        let isTarget: (BindingOverride) -> Bool = { $0 == .bound(.userShortcut(id: id)) }
        globalBindingOverrides = globalBindingOverrides.filter { !isTarget($0.value) }

        let bundledKeys = Set(bundledBundleIdentifiers.map { $0.lowercased() })
        var changedKeys: Set<String> = []

        for index in appProfiles.indices {
            let beforeCount = appProfiles[index].bindingOverrides.count
            appProfiles[index].bindingOverrides = appProfiles[index].bindingOverrides.filter { !isTarget($0.value) }
            if appProfiles[index].bindingOverrides.count != beforeCount {
                changedKeys.insert(appProfiles[index].key)
            }
        }

        appProfiles.removeAll { profile in
            bundledKeys.contains(profile.key)
                && changedKeys.contains(profile.key)
                && profile.bindingOverrides.isEmpty
                && profile.isEnabled
        }

        userShortcuts.removeAll { $0.id == id }
        return true
    }
}
