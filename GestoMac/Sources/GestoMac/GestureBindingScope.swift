import GestoCore

/// Where bindings live: the global list or one app profile. The gesture dialog and the apps tab read and
/// write through it.
enum GestureBindingScope: Equatable {
    case global
    case userProfile(bundleIdentifier: String)
    case bundledProfile(BundledProfileBase)

    /// `false` if a binding cannot be stored in this scope right now.
    func canStore(in settings: GestoSettings) -> Bool {
        switch self {
        case .global:
            true
        case .userProfile(let id):
            settings.appProfile(forBundleIdentifier: id)?.isDeleted == false
        case .bundledProfile(let base):
            settings.isBundledProfileEnabled(base) && !settings.isBundledProfileDeleted(base)
        }
    }

    /// What `gesture` is bound to in this scope, also a reference that no longer resolves.
    func reference(for gesture: GestoGesture, in settings: GestoSettings, defaults: ActionMap) -> ActionReference? {
        switch self {
        case .global: settings.globalReference(for: gesture, defaults: defaults)
        case .userProfile(let id): settings.appProfileReference(for: gesture, bundleIdentifier: id)
        case .bundledProfile(let base): settings.bundledProfileReference(for: gesture, base: base)
        }
    }

    /// Every gesture of this scope that triggers `reference`, in hint order.
    func gestures(for reference: ActionReference, in settings: GestoSettings, defaults: ActionMap) -> [GestoGesture] {
        switch self {
        case .global: settings.globalGestures(for: reference, defaults: defaults)
        case .userProfile(let id): settings.appProfileGestures(for: reference, bundleIdentifier: id)
        case .bundledProfile(let base): settings.bundledProfileGestures(for: reference, base: base)
        }
    }

    /// The action behind `reference`; `nil` if it does not exist (any more).
    func boundAction(for reference: ActionReference, in settings: GestoSettings) -> BoundAction? {
        switch self {
        case .global, .userProfile: settings.boundAction(for: reference)
        case .bundledProfile(let base): settings.boundAction(for: reference, base: base)
        }
    }

    @MainActor
    func choiceGroups(in settings: GestoSettings) -> [GlobalBindingsSettingsModel.ChoiceGroup] {
        let shared = GlobalBindingsSettingsModel.choiceGroups(userShortcuts: settings.userShortcuts)
        guard case .bundledProfile(let base) = self, !base.shortcutTitles.isEmpty else { return shared }
        let profileGroup = GlobalBindingsSettingsModel.ChoiceGroup(
            id: "profileShortcuts",
            title: AppProfilesSettingsModel.groupProfileShortcuts,
            choices: base.shortcutTitles.map {
                GlobalBindingsSettingsModel.Choice(reference: .profileShortcut(title: $0), title: $0)
            }
        )
        return [profileGroup] + shared
    }

    /// Binds `reference` to `gesture`. `false` if the core refused it.
    func bind(
        _ reference: ActionReference, to gesture: GestoGesture, in settings: inout GestoSettings, defaults: ActionMap
    ) -> Bool {
        switch self {
        case .global:
            settings.setGlobalBinding(reference, for: gesture, defaults: defaults)
        case .userProfile(let id):
            settings.setAppProfileBinding(reference, for: gesture, bundleIdentifier: id)
        case .bundledProfile(let base):
            settings.setBundledProfileBinding(reference, for: gesture, base: base)
        }
        // The core refuses silently or with a flag, so the result is read back.
        return self.reference(for: gesture, in: settings, defaults: defaults)?.matches(reference) == true
    }
}
