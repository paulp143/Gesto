import GestoCore
import Observation
import os

/// State of the "Apps" tab (issue #73, #74): the profiles created in the settings and the bundled
/// ones. Bundled profiles can be edited as a diff over their factory defaults (issue #74). Covers
/// add, rename, delete flows, editing and recording gestures for both user and bundled profiles.
@MainActor
@Observable
final class AppProfilesSettingsModel: BindingListModel {
    typealias Target = GlobalBindingsSettingsModel.Hint.Target

    struct ProfileItem: Identifiable, Equatable {
        let bundleIdentifier: String
        let name: String
        let isBundled: Bool
        let isEnabled: Bool
        let hasChanges: Bool
        /// Lowercased bundle identifier, the key for selection and comparison.
        var id: String { bundleIdentifier.lowercased() }
        /// For the icon cache.
        var app: LauncherApp? { LauncherApp(bundleIdentifier: bundleIdentifier, name: name) }
    }

    private enum Selection {
        case user(String)
        case bundled(BundledProfileBase)
    }

    /// Lowercased bundle identifier of the selected profile.
    private(set) var selectedID: String?
    private(set) var recordingTarget: Target?
    var isRecording: Bool { recordingTarget != nil }
    private(set) var hint: GlobalBindingsSettingsModel.Hint?
    private(set) var pendingDuplicate: GlobalBindingsSettingsModel.PendingDuplicate?
    /// A recorded gesture waiting for its action ("Geste hinzufügen"). Not stored.
    private(set) var pendingGesture: GestoGesture?
    /// Shown when the picked app cannot be used.
    private(set) var errorMessage: String?
    /// Shown when the picked app already has a profile, which is selected instead.
    private(set) var infoMessage: String?

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let defaults: ActionMap
    @ObservationIgnored private let capture: GestureCaptureController
    @ObservationIgnored private let picker: any ApplicationPicker
    @ObservationIgnored private let activateAppPicker: any ApplicationPicker
    @ObservationIgnored private let bundledProfiles: [ActionProfile]
    @ObservationIgnored private let bundledBases: [String: BundledProfileBase]
    /// Display names of the bundled profiles, resolved once in `init`. Key: lowercased identifier.
    @ObservationIgnored private let bundledNames: [String: String]
    @ObservationIgnored private var session = 0
    nonisolated private static let logger = Logger(subsystem: "com.gesto.app", category: "gesture")

    static let title = "Apps"
    static var addButton: String { Localization.text(de: "App hinzufügen …", en: "Add App …") }
    static var deleteButton: String { Localization.text(de: "Profil löschen …", en: "Delete Profile …") }
    static func deleteConfirmTitle(name: String) -> String { Localization.text(de: "Profil „\(name)“ löschen?", en: "Delete profile “\(name)”?") }
    static func deleteConfirmMessage(name: String) -> String {
        Localization.text(
            de: "Die Gesten dieses Profils gehen verloren. In \(name) gelten danach wieder die globalen Gesten.",
            en: "The gestures of this profile will be lost. In \(name), the global gestures apply again afterwards."
        )
    }
    static var deleteConfirmButton: String { Localization.text(de: "Löschen", en: "Delete") }
    static let nameLabel = "Name"
    static var emptyNameHint: String {
        Localization.text(
            de: "Der Name darf nicht leer sein und keine Steuerzeichen enthalten.",
            en: "The name must not be empty or contain control characters."
        )
    }
    static var addGestureButton: String { Localization.text(de: "Geste hinzufügen", en: "Add Gesture") }
    static var chooseActionButton: String { Localization.text(de: "Aktion wählen", en: "Choose Action") }
    static var discardButton: String { Localization.text(de: "Verwerfen", en: "Discard") }
    static func overridesCaption(globalTitle: String) -> String { Localization.text(de: "ersetzt global: \(globalTitle)", en: "replaces global: \(globalTitle)") }
    static func existingProfileMessage(name: String) -> String {
        Localization.text(
            de: "Für \(name) gibt es schon ein Profil. Es ist ausgewählt.",
            en: "There is already a profile for \(name). It is selected."
        )
    }
    static var bundledCaption: String { Localization.text(de: "mitgeliefert", en: "bundled") }
    static var bundledChangedCaption: String { Localization.text(de: "mitgeliefert, geändert", en: "bundled, changed") }
    static var bundledOffCaption: String { Localization.text(de: "mitgeliefert, aus", en: "bundled, off") }
    static var emptyListMessage: String {
        Localization.text(
            de: "Noch keine eigenen Profile. Füge eine App hinzu.",
            en: "No custom profiles yet. Add an app."
        )
    }
    static var footer: String {
        Localization.text(
            de: "Die Gesten eines Profils gelten nur in dieser App und ersetzen dort die globale Geste mit denselben Richtungen. Alle anderen globalen Gesten wirken weiter.",
            en: "The gestures of a profile apply only in this app and replace the global gesture with the same directions there. All other global gestures keep working."
        )
    }
    static var pickerMessage: String {
        Localization.text(
            de: "App für ein App-Profil auswählen",
            en: "Choose an app for an app profile"
        )
    }

    static var enabledToggle: String { Localization.text(de: "Profil aktiv", en: "Profile enabled") }
    static func disabledNote(name: String) -> String { Localization.text(de: "Profil aus: In \(name) gelten nur die globalen Gesten.", en: "Profile off: In \(name) only the global gestures apply.") }
    static var factoryResetButton: String {
        Localization.text(
            de: "Auf Werkseinstellung zurücksetzen …",
            en: "Reset to Factory Settings …"
        )
    }
    static func factoryResetConfirmTitle(name: String) -> String { Localization.text(de: "Profil „\(name)“ auf Werkseinstellung zurücksetzen?", en: "Reset profile “\(name)” to factory settings?") }
    static var factoryResetConfirmMessage: String {
        Localization.text(
            de: "Alle geänderten, hinzugefügten und entfernten Gesten dieses Profils gehen verloren. Das Profil wird wieder eingeschaltet.",
            en: "All changed, added and removed gestures of this profile will be lost. The profile is turned on again."
        )
    }
    static var factoryResetConfirmButton: String { Localization.text(de: "Zurücksetzen", en: "Reset") }
    static var groupProfileShortcuts: String { Localization.text(de: "Kürzel des Profils", en: "Profile Shortcuts") }
    static var bundledFooter: String {
        Localization.text(
            de: "Änderungen an mitgelieferten Profilen bleiben bei Updates erhalten. Neue Gesten eines Updates erscheinen automatisch.",
            en: "Changes to bundled profiles are kept across updates. New gestures from an update appear automatically."
        )
    }

    init(
        settings: SettingsModel,
        defaults: ActionMap,
        capture: GestureCaptureController,
        picker: any ApplicationPicker,
        bundledProfiles: [ActionProfile],
        activateAppPicker: any ApplicationPicker = OpenPanelApplicationPicker(message: GlobalBindingsSettingsModel.activateAppPickerMessage),
        appName: @MainActor (String) -> String? = { LauncherAppReader.installedApp(bundleIdentifier: $0)?.name }
    ) {
        self.settings = settings
        self.defaults = defaults
        self.capture = capture
        self.picker = picker
        self.activateAppPicker = activateAppPicker
        self.bundledProfiles = bundledProfiles

        var bases: [String: BundledProfileBase] = [:]
        var names: [String: String] = [:]
        for profile in bundledProfiles {
            let base = BundledProfileBase(profile)
            let key = base.key
            bases[key] = base
            names[key] = appName(profile.bundleIdentifier) ?? profile.bundleIdentifier
        }
        self.bundledBases = bases
        self.bundledNames = names
        self.selectedID = (bundledProfiles.map { $0.bundleIdentifier.lowercased() } +
            settings.settings.appProfiles.map(\.key)).first
    }

    // MARK: - Selection

    private var selection: Selection? {
        guard let id = selectedID else { return nil }
        if let base = bundledBases[id] {
            return .bundled(base)
        }
        if settings.settings.appProfile(forBundleIdentifier: id) != nil {
            return .user(id)
        }
        return nil
    }

    var isSelectedProfileBundled: Bool {
        if case .bundled = selection { return true }
        return false
    }

    var isSelectedProfileEnabled: Bool {
        switch selection {
        case .user:
            return true
        case .bundled(let base):
            return settings.isBundledProfileEnabled(base)
        case nil:
            return false
        }
    }

    /// Bundled and has changes (overrides or switched off).
    var canResetSelectedProfile: Bool {
        switch selection {
        case .user, nil:
            return false
        case .bundled(let base):
            return settings.bundledProfileHasChanges(base)
        }
    }

    /// User profile, or bundled and switched on.
    var canEditSelectedProfile: Bool {
        switch selection {
        case .user:
            return true
        case .bundled(let base):
            return settings.isBundledProfileEnabled(base)
        case nil:
            return false
        }
    }

    // MARK: - Reading

    /// Bundled profiles and the user's profiles, sorted by name. A stored entry whose identifier
    /// is bundled is not listed as a user profile.
    var profiles: [ProfileItem] {
        let bundledKeys = Set(bundledBases.keys)
        let bundled = bundledProfiles.compactMap { profile -> ProfileItem? in
            let id = profile.bundleIdentifier.lowercased()
            guard let base = bundledBases[id] else { return nil }
            return ProfileItem(
                bundleIdentifier: profile.bundleIdentifier,
                name: bundledNames[id] ?? profile.bundleIdentifier,
                isBundled: true,
                isEnabled: settings.isBundledProfileEnabled(base),
                hasChanges: settings.bundledProfileHasChanges(base)
            )
        }
        let user = settings.settings.appProfiles
            .filter { !bundledKeys.contains($0.key) }
            .map {
                ProfileItem(
                    bundleIdentifier: $0.bundleIdentifier,
                    name: $0.name,
                    isBundled: false,
                    isEnabled: true,
                    hasChanges: false
                )
            }
        return (bundled + user).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var selectedProfile: ProfileItem? {
        profiles.first { $0.id == selectedID }
    }

    /// The selected user profile; `nil` for a bundled or no selection.
    private var selectedUserProfile: StoredAppProfile? {
        guard case .user(let id) = selection else { return nil }
        return settings.settings.appProfile(forBundleIdentifier: id)
    }

    /// The selected bundled profile base; `nil` for a user or no selection.
    private var selectedBundledProfileBase: BundledProfileBase? {
        guard case .bundled(let base) = selection else { return nil }
        return base
    }

    /// Editable rows of the selected profile in hint order; `[]` if none is selected.
    var rows: [GlobalBindingsSettingsModel.Row] {
        switch selection {
        case .user(let id):
            return userRows(bundleIdentifier: id)
        case .bundled(let base):
            return bundledRows(base)
        case nil:
            return []
        }
    }

    private func userRows(bundleIdentifier id: String) -> [GlobalBindingsSettingsModel.Row] {
        let userShortcuts = settings.userShortcuts
        let globals = settings.globalBindings(defaults: defaults)
        return settings.settings.appProfileBindingEntries(bundleIdentifier: id).map { entry in
            let gesture = entry.gesture
            let reference = entry.reference
            let action = settings.settings.boundAction(for: reference)
            let actionTitle = ActionPresentation.title(for: reference, userShortcuts: userShortcuts)
            let shortcutText = action.flatMap(ActionPresentation.shortcutText(for:))
            let state: GlobalBindingsSettingsModel.Row.State = action == nil ? .missingShortcut : .added
            let caption: String?
            if action == nil {
                caption = GlobalBindingsSettingsModel.missingShortcutCaption
            } else {
                caption = globals.action(for: gesture).map { Self.overridesCaption(globalTitle: ActionPresentation.title(for: $0)) }
            }
            var label = Localization.text(de: "\(actionTitle), Geste \(GesturePresentation.accessibilityLabel(for: gesture))", en: "\(actionTitle), gesture \(GesturePresentation.accessibilityLabel(for: gesture))")
            if let shortcutText {
                label += Localization.text(de: ", Kürzel \(shortcutText)", en: ", shortcut \(shortcutText)")
            }
            if let caption {
                label += ", \(caption)"
            }
            return GlobalBindingsSettingsModel.Row(
                gesture: gesture,
                reference: reference,
                state: state,
                canResetToDefault: false,
                actionTitle: actionTitle,
                shortcutText: shortcutText,
                caption: caption,
                switchableAction: nil,
                accessibilityLabel: label
            )
        }
    }

    private func bundledRows(_ base: BundledProfileBase) -> [GlobalBindingsSettingsModel.Row] {
        let entries = settings.settings.bundledProfileEntries(base)
        let userShortcuts = settings.userShortcuts
        let globals = settings.globalBindings(defaults: defaults)

        return entries.map { entry in
            let g = entry.gesture
            let ref = entry.reference
            let defaultTitle: String?
            switch entry.origin {
            case .standard, .added:
                defaultTitle = nil
            case .changed(let def), .removed(let def), .template(let def):
                defaultTitle = ActionPresentation.title(for: def, userShortcuts: userShortcuts)
            }

            let actionTitle: String
            if let ref {
                actionTitle = ActionPresentation.title(for: ref, userShortcuts: userShortcuts)
            } else if let defaultTitle {
                actionTitle = defaultTitle
            } else {
                actionTitle = ""
            }

            let boundAction = ref.flatMap { settings.settings.boundAction(for: $0, base: base) }
            let state: GlobalBindingsSettingsModel.Row.State
            let caption: String?

            if ref != nil && boundAction == nil {
                state = .missingShortcut
                caption = GlobalBindingsSettingsModel.missingShortcutCaption
            } else {
                switch entry.origin {
                case .standard:
                    state = .standard
                    caption = globals.action(for: g).map { Self.overridesCaption(globalTitle: ActionPresentation.title(for: $0)) }
                case .changed:
                    state = .changed
                    caption = defaultTitle.map(GlobalBindingsSettingsModel.changedCaption)
                case .added:
                    state = .added
                    caption = GlobalBindingsSettingsModel.addedCaption
                case .removed:
                    state = .removed
                    caption = defaultTitle.map(GlobalBindingsSettingsModel.removedCaption)
                case .template:
                    state = .template
                    caption = defaultTitle.map(GlobalBindingsSettingsModel.templateCaption(title:))
                }
            }

            let shortcutText = boundAction.flatMap(ActionPresentation.shortcutText(for:))

            var label = Localization.text(de: "\(actionTitle), Geste \(GesturePresentation.accessibilityLabel(for: g))", en: "\(actionTitle), gesture \(GesturePresentation.accessibilityLabel(for: g))")
            if let shortcutText {
                label += Localization.text(de: ", Kürzel \(shortcutText)", en: ", shortcut \(shortcutText)")
            }
            if let caption {
                label += ", \(caption)"
            }

            let canResetToDefault: Bool
            if case .changed = entry.origin {
                canResetToDefault = true
            } else {
                canResetToDefault = false
            }

            return GlobalBindingsSettingsModel.Row(
                gesture: g,
                reference: ref,
                state: state,
                canResetToDefault: canResetToDefault,
                actionTitle: actionTitle,
                shortcutText: shortcutText,
                caption: caption,
                switchableAction: nil,
                accessibilityLabel: label
            )
        }
    }

    var choiceGroups: [GlobalBindingsSettingsModel.ChoiceGroup] {
        let globalGroups = GlobalBindingsSettingsModel.choiceGroups(userShortcuts: settings.userShortcuts)
        if case .bundled(let base) = selection, !base.shortcutTitles.isEmpty {
            let profileGroup = GlobalBindingsSettingsModel.ChoiceGroup(
                id: "profileShortcuts",
                title: Self.groupProfileShortcuts,
                choices: base.shortcutTitles.map {
                    GlobalBindingsSettingsModel.Choice(reference: .profileShortcut(title: $0), title: $0)
                }
            )
            return [profileGroup] + globalGroups
        }
        return globalGroups
    }

    /// Identifiers of the bundled profiles, which a new profile may not use.
    var reservedBundleIdentifiers: [String] { bundledProfiles.map(\.bundleIdentifier) }

    /// Title of the global action that `gesture` overrides in the profile's app; `nil` if none.
    func overriddenGlobalTitle(for gesture: GestoGesture) -> String? {
        settings.globalBindings(defaults: defaults).action(for: gesture).map { ActionPresentation.title(for: $0) }
    }

    // MARK: - Selection and profiles

    func select(_ id: String?) {
        cancelRecording()
        pendingGesture = nil
        pendingDuplicate = nil
        hint = nil
        errorMessage = nil
        infoMessage = nil
        selectedID = id
    }

    /// Asks for an app. An app with a profile, bundled or the user's, is selected instead of
    /// getting a second one. A new profile starts empty (issue #73).
    func addProfile() {
        guard !isRecording else { return }
        picker.pickApplication { [weak self] result in
            guard let self else { return }
            switch result {
            case .cancelled:
                return
            case .invalid:
                self.errorMessage = AppMenuSettingsModel.invalidAppMessage
            case .picked(let app):
                let id = app.bundleIdentifier.lowercased()
                if let existing = self.profiles.first(where: { $0.id == id }) {
                    self.select(id)
                    self.infoMessage = Self.existingProfileMessage(name: existing.name)
                } else if self.settings.addAppProfile(app, reservedBundleIdentifiers: self.reservedBundleIdentifiers) {
                    self.select(id)
                }
            }
        }
    }

    /// Renames the selected user profile. A refused name leaves the stored name as it was.
    func renameSelectedProfile(to name: String) {
        guard !isRecording, let id = selectedUserProfile?.key else { return }
        guard settings.renameAppProfile(bundleIdentifier: id, to: name) else {
            hint = GlobalBindingsSettingsModel.Hint(target: .newBinding, text: Self.emptyNameHint, isError: true)
            return
        }
        // Only the name field's own hint is cleared; a row hint stays.
        if hint?.target == .newBinding {
            hint = nil
        }
    }

    /// Deletes the selected user profile. The neighbour in the list gets the selection.
    func deleteSelectedProfile() {
        guard !isRecording, let id = selectedUserProfile?.key else { return }
        let index = profiles.firstIndex { $0.id == id } ?? 0
        guard settings.removeAppProfile(bundleIdentifier: id) else { return }
        let remaining = profiles
        let next = remaining.indices.contains(index) ? remaining[index] : remaining.last
        select(next?.id)
    }

    // MARK: - Bundled profile toggle and reset

    /// Bundled only. Refused while recording. Switching off drops a pending gesture, duplicate and hint.
    func setSelectedProfileEnabled(_ enabled: Bool) {
        guard !isRecording else { return }
        guard case .bundled(let base) = selection else { return }
        settings.setBundledProfileEnabled(enabled, base: base)
        if !enabled {
            pendingGesture = nil
            pendingDuplicate = nil
            hint = nil
        }
    }

    /// Bundled only. Cancels a recording, clears pending state, then `settings.resetBundledProfile`.
    func resetSelectedProfileToFactory() {
        guard case .bundled(let base) = selection else { return }
        cancelRecording()
        pendingGesture = nil
        pendingDuplicate = nil
        hint = nil
        settings.resetBundledProfile(base)
    }

    // MARK: - Gestures

    /// "Geste hinzufügen": records a gesture that has no action yet.
    func startAddingGesture() {
        toggleRecording(for: .newBinding)
    }

    /// Gives the pending gesture its action. Asks first if the profile already uses the action.
    func choosePendingAction(_ reference: ActionReference) {
        guard let gesture = pendingGesture, canEditSelectedProfile, let selection else { return }
        let assignment = GestureAssignment.evaluate(.gesture(gesture), freeIn: profileBindings(for: selection))
        if case .accepted = assignment, profileReference(for: gesture, in: selection) == nil {
            // Free: continue below.
        } else {
            pendingGesture = nil
            hint = occupiedHint(for: gesture, target: .newBinding)
            return
        }
        let others = profileGestures(for: reference, in: selection).filter { $0 != gesture }
        if others.isEmpty {
            commit(reference, gesture, target: .newBinding)
        } else {
            pendingDuplicate = GlobalBindingsSettingsModel.PendingDuplicate(
                gesture: gesture, reference: reference, otherGestures: others, target: .newBinding
            )
        }
    }

    func discardPendingGesture() {
        pendingGesture = nil
        hint = nil
    }

    func cancelRecording() {
        session += 1
        guard recordingTarget != nil else { return }
        capture.cancelCapture()
        recordingTarget = nil
        hint = nil
    }

    // MARK: - BindingListModel

    func setAction(_ reference: ActionReference, for gesture: GestoGesture) {
        guard !isRecording, canEditSelectedProfile, let selection else { return }
        guard !reference.matches(profileReference(for: gesture, in: selection)) else { return }
        let others = profileGestures(for: reference, in: selection).filter { $0 != gesture }
        if others.isEmpty {
            commit(reference, gesture, target: .row(gesture))
        } else {
            pendingDuplicate = GlobalBindingsSettingsModel.PendingDuplicate(
                gesture: gesture, reference: reference, otherGestures: others, target: .row(gesture)
            )
        }
    }

    func pickAppToActivate(for gesture: GestoGesture) {
        pickApp(target: .row(gesture), isStillValid: { true }) { [weak self] app in
            self?.setAction(.activateApp(app), for: gesture)
        }
    }

    func pickAppForPendingGesture() {
        guard let gesture = pendingGesture else { return }
        pickApp(target: .newBinding, isStillValid: { [weak self] in self?.pendingGesture == gesture }) { [weak self] app in
            self?.choosePendingAction(.activateApp(app))
        }
    }

    private func pickApp(
        target: Target,
        isStillValid: @escaping @MainActor () -> Bool,
        onPicked: @escaping @MainActor (LauncherApp) -> Void
    ) {
        guard !isRecording, canEditSelectedProfile, let id = selectedID else { return }
        activateAppPicker.pickApplication { [weak self] result in
            guard let self, !self.isRecording, self.selectedID == id, isStillValid() else { return }
            switch result {
            case .cancelled:
                break
            case .invalid:
                self.hint = GlobalBindingsSettingsModel.Hint(
                    target: target,
                    text: AppMenuSettingsModel.invalidAppMessage,
                    isError: true
                )
            case .picked(let app):
                onPicked(app)
            }
        }
    }

    func removeBinding(for gesture: GestoGesture) {
        guard !isRecording, canEditSelectedProfile else { return }
        switch selection {
        case .user(let id):
            settings.setAppProfileBinding(nil, for: gesture, bundleIdentifier: id)
        case .bundled(let base):
            settings.setBundledProfileBinding(nil, for: gesture, base: base)
        case nil:
            return
        }
        if hint?.target == .row(gesture) {
            hint = nil
        }
    }

    func resetBinding(for gesture: GestoGesture) {
        guard !isRecording, canEditSelectedProfile else { return }
        switch selection {
        case .user:
            // User profile rows have no default to return to.
            break
        case .bundled(let base):
            settings.resetBundledProfileBinding(for: gesture, base: base)
            if hint?.target == .row(gesture) {
                hint = nil
            }
        case nil:
            break
        }
    }

    /// "Aktivieren" on a template row (issue #79). Bundled, switched on, not recording only.
    func activateTemplate(for gesture: GestoGesture) {
        guard !isRecording, canEditSelectedProfile, case .bundled(let base) = selection else { return }
        guard let template = base.templateReferences[gesture] else { return }
        if settings.activateBundledTemplate(for: gesture, base: base) {
            let title = ActionPresentation.title(for: template, userShortcuts: settings.userShortcuts)
            hint = GlobalBindingsSettingsModel.Hint(
                target: .row(gesture),
                text: GlobalBindingsSettingsModel.savedHint(gesture: gesture.description, actionTitle: title),
                isError: false
            )
        }
    }

    func toggleRecording(for target: Target) {
        if recordingTarget == target {
            cancelRecording()
            return
        }
        guard canEditSelectedProfile else { return }
        if case .row(let gesture) = target, !canRecord(gesture) {
            return
        }
        session += 1
        let current = session
        hint = nil
        pendingDuplicate = nil
        // A gesture waiting for its action belongs to the previous recording; it is no longer valid.
        pendingGesture = nil
        // A capture this model started must not stay armed and swallow the next stroke.
        if recordingTarget != nil {
            capture.cancelCapture()
        }
        let started = capture.beginCapture { [weak self] result in
            self?.finish(result, target: target, session: current)
        }
        guard started else {
            recordingTarget = nil
            hint = GlobalBindingsSettingsModel.Hint(
                target: target, text: GlobalBindingsSettingsModel.unavailableHint, isError: true
            )
            return
        }
        recordingTarget = target
    }

    func confirmDuplicate() {
        guard let p = pendingDuplicate else { return }
        pendingDuplicate = nil
        commit(p.reference, p.gesture, target: p.target)
    }

    func cancelDuplicate() {
        guard let p = pendingDuplicate else { return }
        pendingDuplicate = nil
        hint = GlobalBindingsSettingsModel.Hint(
            target: p.target, text: GlobalBindingsSettingsModel.duplicateCancelledHint, isError: false
        )
    }

    // MARK: - Private

    private func profileBindings(for selection: Selection) -> ActionBindings {
        switch selection {
        case .user(let id):
            settings.settings.appProfileBindings(bundleIdentifier: id)
        case .bundled(let base):
            settings.settings.bundledProfileBindings(base)
        }
    }

    private func profileReference(for gesture: GestoGesture, in selection: Selection) -> ActionReference? {
        switch selection {
        case .user(let id):
            settings.settings.appProfileReference(for: gesture, bundleIdentifier: id)
        case .bundled(let base):
            settings.settings.bundledProfileReference(for: gesture, base: base)
        }
    }

    private func profileGestures(for reference: ActionReference, in selection: Selection) -> [GestoGesture] {
        switch selection {
        case .user(let id):
            settings.settings.appProfileGestures(for: reference, bundleIdentifier: id)
        case .bundled(let base):
            settings.settings.bundledProfileGestures(for: reference, base: base)
        }
    }

    private func boundAction(for reference: ActionReference, in selection: Selection) -> BoundAction? {
        switch selection {
        case .user:
            settings.settings.boundAction(for: reference)
        case .bundled(let base):
            settings.settings.boundAction(for: reference, base: base)
        }
    }

    private func moveBinding(from source: GestoGesture, to target: GestoGesture, in selection: Selection) -> Bool {
        switch selection {
        case .user(let id):
            settings.moveAppProfileBinding(from: source, to: target, bundleIdentifier: id)
        case .bundled(let base):
            settings.moveBundledProfileBinding(from: source, to: target, base: base)
        }
    }

    private func occupiedHint(for gesture: GestoGesture, target: Target) -> GlobalBindingsSettingsModel.Hint {
        let title = selection.flatMap { profileBindings(for: $0).action(for: gesture) }
            .map { ActionPresentation.title(for: $0) } ?? GlobalBindingsSettingsModel.missingShortcutCaption
        return GlobalBindingsSettingsModel.Hint(
            target: target,
            text: GlobalBindingsSettingsModel.conflictHint(gesture: gesture.description, actionTitle: title),
            isError: true
        )
    }

    private func canRecord(_ gesture: GestoGesture) -> Bool {
        guard let selection,
              let reference = profileReference(for: gesture, in: selection) else { return false }
        return boundAction(for: reference, in: selection) != nil
    }

    private func commit(_ reference: ActionReference, _ gesture: GestoGesture, target: Target) {
        let success: Bool
        switch selection {
        case .user(let id):
            success = settings.setAppProfileBinding(reference, for: gesture, bundleIdentifier: id)
        case .bundled(let base):
            success = settings.setBundledProfileBinding(reference, for: gesture, base: base)
        case nil:
            return
        }
        guard success else { return }
        let actionTitle = ActionPresentation.title(for: reference, userShortcuts: settings.userShortcuts)
        hint = GlobalBindingsSettingsModel.Hint(
            target: target,
            text: GlobalBindingsSettingsModel.savedHint(gesture: gesture.description, actionTitle: actionTitle),
            isError: false
        )
        if target == .newBinding {
            pendingGesture = nil
        }
        Self.logger.info("Set \(gesture.description, privacy: .private) in an app profile")
    }

    private func finish(_ result: GestureCapture, target: Target, session current: Int) {
        guard current == session, recordingTarget == target else { return }
        recordingTarget = nil
        switch target {
        case .newBinding:
            finishNewBinding(result)
        case .row(let source):
            finishReRecording(result, source: source)
        }
    }

    private func finishNewBinding(_ result: GestureCapture) {
        guard let selection else {
            hint = GlobalBindingsSettingsModel.Hint(
                target: .newBinding, text: GlobalBindingsSettingsModel.interruptedHint, isError: true
            )
            return
        }
        let assignment = GestureAssignment.evaluate(result, freeIn: profileBindings(for: selection))
        switch assignment {
        case .accepted(let gesture):
            if profileReference(for: gesture, in: selection) != nil {
                hint = GlobalBindingsSettingsModel.Hint(
                    target: .newBinding,
                    text: GlobalBindingsSettingsModel.conflictHint(
                        gesture: gesture.description,
                        actionTitle: GlobalBindingsSettingsModel.missingShortcutCaption
                    ),
                    isError: true
                )
            } else {
                pendingGesture = gesture
                hint = nil
            }
        case .conflict, .noGesture, .tooManyDirections, .interrupted:
            hint = GlobalBindingsSettingsModel.refusalHint(assignment, target: .newBinding, trigger: settings.gestureTrigger)
        }
    }

    private func finishReRecording(_ result: GestureCapture, source: GestoGesture) {
        guard let selection,
              let reference = profileReference(for: source, in: selection),
              let action = boundAction(for: reference, in: selection) else {
            hint = GlobalBindingsSettingsModel.Hint(target: .row(source), text: GlobalBindingsSettingsModel.interruptedHint, isError: true)
            return
        }
        let title = ActionPresentation.title(for: reference, userShortcuts: settings.userShortcuts)
        let assignment = GestureAssignment.evaluate(
            result,
            for: action,
            replacing: source,
            globalBindings: profileBindings(for: selection)
        )
        switch assignment {
        case .accepted(let gesture) where gesture == source:
            hint = GlobalBindingsSettingsModel.Hint(
                target: .row(source),
                text: GlobalBindingsSettingsModel.savedHint(gesture: gesture.description, actionTitle: title),
                isError: false
            )
        case .accepted(let gesture):
            if profileReference(for: gesture, in: selection) != nil {
                hint = occupiedHint(for: gesture, target: .row(source))
            } else if moveBinding(from: source, to: gesture, in: selection) {
                hint = GlobalBindingsSettingsModel.Hint(
                    target: .row(gesture),
                    text: GlobalBindingsSettingsModel.savedHint(gesture: gesture.description, actionTitle: title),
                    isError: false
                )
                Self.logger.info("Re-recorded \(source.description, privacy: .private) in an app profile")
            } else {
                hint = GlobalBindingsSettingsModel.Hint(target: .row(source), text: GlobalBindingsSettingsModel.interruptedHint, isError: true)
            }
        case .conflict, .noGesture, .tooManyDirections, .interrupted:
            hint = GlobalBindingsSettingsModel.refusalHint(assignment, target: .row(source), trigger: settings.gestureTrigger)
        }
    }
}
