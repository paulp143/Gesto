import GestoCore

/// Where a gesture lives: the global gestures, or an app profile (issues #344, #346). One small interface over
/// the mutators of the core, so the list and the dialog are the same everywhere.
public enum GestureScope: Equatable, Sendable {
    case global

    public func rows(_ settings: GestoSettings) -> [GestureRow] {
        switch self {
        case .global: Self.globalRows(settings, defaults: LinuxActionMap.defaults)
        }
    }

    /// Takes the gesture away: a default stays listed as removed, an added gesture disappears.
    public func remove(_ gesture: Gesture, in settings: inout GestoSettings) {
        settings.changeDroppingReleasedShortcuts { settings in
            switch self {
            case .global: settings.setGlobalBinding(nil, for: gesture, defaults: LinuxActionMap.defaults)
            }
        }
    }

    /// Brings a default back, or drops an added gesture.
    public func reset(_ gesture: Gesture, in settings: inout GestoSettings) {
        settings.changeDroppingReleasedShortcuts { settings in
            switch self {
            case .global: settings.resetGlobalBinding(for: gesture)
            }
        }
    }

    /// What `gesture` does in this scope, `nil` if nothing or nothing Linux can perform (such a binding is not
    /// shown, so it counts as free).
    func performableReference(for gesture: Gesture, in settings: GestoSettings) -> ActionReference? {
        switch self {
        case .global:
            guard let reference = settings.globalReference(for: gesture, defaults: LinuxActionMap.defaults),
                  let bound = settings.boundAction(for: reference),
                  LinuxActionMap.isPerformable(bound) else { return nil }
            return reference
        }
    }

    /// Binds `reference` to `gesture`, or takes the gesture away for `nil`.
    func bind(_ reference: ActionReference?, to gesture: Gesture, in settings: inout GestoSettings) {
        switch self {
        case .global: settings.setGlobalBinding(reference, for: gesture, defaults: LinuxActionMap.defaults)
        }
    }

    static func globalRows(_ settings: GestoSettings, defaults: ActionMap) -> [GestureRow] {
        settings.globalBindingEntries(defaults: defaults).compactMap { entry in
            let isRemoved = entry.reference == nil
            let defaultReference: ActionReference? = switch entry.origin {
            case .changed(let reference), .removed(let reference): reference
            case .standard, .added: nil
            }
            guard let reference = entry.reference ?? defaultReference,
                  let bound = settings.boundAction(for: reference),
                  LinuxActionMap.isPerformable(bound) else { return nil }
            var action: GestureAction?
            if case .builtIn(let builtIn) = bound, !isRemoved { action = builtIn }
            let defaultTitle = defaultReference.flatMap { settings.boundAction(for: $0) }.map(LinuxActionPresentation.title(for:))
            let caption: String? = switch entry.origin {
            case .standard: nil
            case .added: Localization.text(de: "hinzugefügt", en: "added")
            case .changed:
                defaultTitle.map { Localization.text(de: "geändert – Standard: \($0)", en: "changed – default: \($0)") }
            case .removed:
                defaultTitle.map { Localization.text(de: "entfernt – Standard: \($0)", en: "removed – default: \($0)") }
            }
            return GestureRow(
                gesture: entry.gesture,
                arrows: LinuxActionPresentation.arrows(entry.gesture),
                title: LinuxActionPresentation.title(for: bound),
                action: action,
                isEnabled: action.map { !settings.disabledActions.contains($0) } ?? true,
                isChanged: entry.origin != .standard,
                state: isRemoved ? .removed : .active,
                caption: caption,
                canReset: entry.origin != .standard,
                canRemove: !isRemoved
            )
        }
    }
}

extension GestoSettings {
    /// Runs `body`, then drops the user shortcuts that this change released and nothing uses any more. A
    /// shortcut that was unused before stays: only the change at hand cleans up after itself.
    public mutating func changeDroppingReleasedShortcuts(_ body: (inout GestoSettings) -> Void) {
        let used = userShortcuts.map(\.id).filter { userShortcutUsageCount(id: $0) > 0 }
        body(&self)
        for id in used where userShortcutUsageCount(id: id) == 0 {
            removeUserShortcut(id: id)
        }
    }
}
