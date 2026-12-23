import GestoCore

/// Where a gesture lives: the global gestures, or an app profile (issues #344, #346). One small interface over
/// the mutators of the core, so the list and the dialog are the same everywhere.
public enum GestureScope: Equatable, Sendable {
    case global
    /// A profile that comes with Gesto or a JSON file of the user; its changes are stored as a difference.
    case bundledProfile(BundledProfileBase)
    /// A profile the user created in the settings.
    case ownProfile(bundleIdentifier: String)

    public func rows(_ settings: GestoSettings) -> [GestureRow] {
        switch self {
        case .global: Self.globalRows(settings, defaults: LinuxActionMap.defaults)
        case .bundledProfile(let base): bundledRows(settings, base: base)
        case .ownProfile(let identifier): ownRows(settings, identifier: identifier)
        }
    }

    /// Takes the gesture away: a default stays listed as removed, an added gesture disappears.
    public func remove(_ gesture: Gesture, in settings: inout GestoSettings) {
        settings.changeDroppingReleasedShortcuts { bind(nil, to: gesture, in: &$0) }
    }

    /// Brings a default back, or drops an added gesture.
    public func reset(_ gesture: Gesture, in settings: inout GestoSettings) {
        settings.changeDroppingReleasedShortcuts { settings in
            switch self {
            case .global: settings.resetGlobalBinding(for: gesture)
            case .bundledProfile(let base): settings.resetBundledProfileBinding(for: gesture, base: base)
            // An own profile has no default.
            case .ownProfile: bind(nil, to: gesture, in: &settings)
            }
        }
    }

    /// Switches on an inactive template of a bundled profile.
    @discardableResult
    public func activateTemplate(_ gesture: Gesture, in settings: inout GestoSettings) -> Bool {
        guard case .bundledProfile(let base) = self else { return false }
        return settings.activateBundledTemplate(for: gesture, base: base)
    }

    /// Why a profile cannot be changed.
    public static var notStorableMessage: String {
        Localization.text(
            de: "Nicht änderbar: Die Kennung des Profils enthält ein Leerzeichen.",
            en: "Cannot be changed: the profile identifier contains a space.")
    }

    /// `false` if the settings cannot keep a change of this scope: a profile with an identifier the core does not
    /// store, or one that is deleted or gone.
    func isStorable(in settings: GestoSettings) -> Bool {
        switch self {
        case .global: true
        case .bundledProfile(let base):
            Self.canStore(base.bundleIdentifier) && !settings.isBundledProfileDeleted(base)
        case .ownProfile(let identifier):
            settings.appProfile(forBundleIdentifier: identifier)?.isDeleted == false
        }
    }

    /// The action a reference stands for in this scope; a profile shortcut only exists in its profile.
    func boundAction(for reference: ActionReference, in settings: GestoSettings) -> BoundAction? {
        if case .bundledProfile(let base) = self { return settings.boundAction(for: reference, base: base) }
        return settings.boundAction(for: reference)
    }

    /// The shortcuts that only this scope offers.
    var ownShortcuts: [ActionReference] {
        guard case .bundledProfile(let base) = self else { return [] }
        return base.shortcutTitles.map { .profileShortcut(title: $0) }
    }

    /// What `gesture` does in this scope, `nil` if nothing or nothing Linux can perform (such a binding is not
    /// shown, so it counts as free).
    func performableReference(for gesture: Gesture, in settings: GestoSettings) -> ActionReference? {
        let reference: ActionReference? = switch self {
        case .global: settings.globalReference(for: gesture, defaults: LinuxActionMap.defaults)
        case .bundledProfile(let base): settings.bundledProfileReference(for: gesture, base: base)
        case .ownProfile(let identifier): settings.appProfileReference(for: gesture, bundleIdentifier: identifier)
        }
        guard let reference, let bound = boundAction(for: reference, in: settings),
              LinuxActionMap.isPerformable(bound) else { return nil }
        return reference
    }

    /// Binds `reference` to `gesture`, or takes the gesture away for `nil`.
    public func bind(_ reference: ActionReference?, to gesture: Gesture, in settings: inout GestoSettings) {
        switch self {
        case .global: settings.setGlobalBinding(reference, for: gesture, defaults: LinuxActionMap.defaults)
        case .bundledProfile(let base): settings.setBundledProfileBinding(reference, for: gesture, base: base)
        case .ownProfile(let identifier):
            settings.setAppProfileBinding(reference, for: gesture, bundleIdentifier: identifier)
        }
    }

    // MARK: Rows

    /// `false` for a profile whose identifier the settings file cannot store (only a hand-written file has one).
    static func canStore(_ identifier: String) -> Bool {
        LauncherApp(bundleIdentifier: identifier, name: identifier) != nil
    }

    private static func row(
        _ gesture: Gesture, bound: BoundAction, action: GestureAction? = nil, isEnabled: Bool = true,
        isChanged: Bool, state: GestureRow.State, caption: String?, canReset: Bool, canRemove: Bool
    ) -> GestureRow {
        GestureRow(
            gesture: gesture, arrows: LinuxActionPresentation.arrows(gesture),
            title: LinuxActionPresentation.title(for: bound), action: action, isEnabled: isEnabled,
            isChanged: isChanged, state: state, caption: caption, canReset: canReset, canRemove: canRemove
        )
    }

    private static func changedCaption(_ title: String) -> String {
        Localization.text(de: "geändert – Standard: \(title)", en: "changed – default: \(title)")
    }

    private static func removedCaption(_ title: String) -> String {
        Localization.text(de: "entfernt – Standard: \(title)", en: "removed – default: \(title)")
    }

    private static var addedCaption: String { Localization.text(de: "hinzugefügt", en: "added") }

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
            case .added: addedCaption
            case .changed: defaultTitle.map(changedCaption)
            case .removed: defaultTitle.map(removedCaption)
            }
            return row(
                entry.gesture, bound: bound, action: action,
                isEnabled: action.map { !settings.disabledActions.contains($0) } ?? true,
                isChanged: entry.origin != .standard, state: isRemoved ? .removed : .active, caption: caption,
                canReset: entry.origin != .standard, canRemove: !isRemoved
            )
        }
    }

    private func bundledRows(_ settings: GestoSettings, base: BundledProfileBase) -> [GestureRow] {
        let storable = Self.canStore(base.bundleIdentifier)
        return settings.bundledProfileEntries(base).compactMap { entry in
            var state: GestureRow.State = .active
            var defaultReference: ActionReference?
            var template: ActionReference?
            switch entry.origin {
            case .changed(let reference): defaultReference = reference
            case .removed(let reference): (defaultReference, state) = (reference, .removed)
            case .template(let reference): (template, state) = (reference, .template)
            case .standard, .added: break
            }
            guard let reference = entry.reference ?? defaultReference ?? template,
                  let bound = settings.boundAction(for: reference, base: base),
                  LinuxActionMap.isPerformable(bound) else { return nil }
            let defaultTitle = defaultReference.flatMap { settings.boundAction(for: $0, base: base) }
                .map(LinuxActionPresentation.title(for:))
            var caption: String? = switch entry.origin {
            case .standard: nil
            case .added: Self.addedCaption
            case .changed: defaultTitle.map(Self.changedCaption)
            case .removed: defaultTitle.map(Self.removedCaption)
            case .template:
                Localization.text(
                    de: "Vorlage: \(LinuxActionPresentation.title(for: bound)) (aus)",
                    en: "Template: \(LinuxActionPresentation.title(for: bound)) (off)")
            }
            if !storable {
                state = .unavailable
                caption = Self.notStorableMessage
            }
            let isChanged = entry.origin != .standard && state != .template
            return Self.row(
                entry.gesture, bound: bound, isChanged: isChanged, state: state, caption: caption,
                canReset: storable && isChanged, canRemove: storable && state == .active
            )
        }
    }

    private func ownRows(_ settings: GestoSettings, identifier: String) -> [GestureRow] {
        settings.appProfileBindingEntries(bundleIdentifier: identifier).compactMap { entry in
            guard let bound = settings.boundAction(for: entry.reference), LinuxActionMap.isPerformable(bound) else {
                return nil
            }
            return Self.row(
                entry.gesture, bound: bound, isChanged: false, state: .active, caption: nil,
                canReset: false, canRemove: true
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
