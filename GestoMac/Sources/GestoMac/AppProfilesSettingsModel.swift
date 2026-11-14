import GestoCore
import Observation
import os

/// State of the "Apps" tab (issue #73): the profiles created in the settings and the bundled ones.
/// Bundled profiles are read-only until issue #74. Covers the add, rename and delete flow and the
/// recording of gestures for a user profile.
@MainActor
@Observable
final class AppProfilesSettingsModel: BindingListModel {
    typealias Target = GlobalBindingsSettingsModel.Hint.Target

    struct ProfileItem: Identifiable, Equatable {
        let bundleIdentifier: String
        let name: String
        let isBundled: Bool
        /// Lowercased bundle identifier, the key for selection and comparison.
        var id: String { bundleIdentifier.lowercased() }
        /// For the icon cache.
        var app: LauncherApp? { LauncherApp(bundleIdentifier: bundleIdentifier, name: name) }
    }

    /// One binding of a bundled profile, shown read-only.
    struct ReadOnlyRow: Identifiable, Equatable {
        let gesture: GestoGesture
        let actionTitle: String
        let shortcutText: String?
        let accessibilityLabel: String
        var id: String { "bundled." + gesture.directions.map(\.rawValue).joined(separator: "-") }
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
    @ObservationIgnored private let bundledProfiles: [ActionProfile]
    /// Display names of the bundled profiles, resolved once in `init`. Key: lowercased identifier.
    @ObservationIgnored private let bundledNames: [String: String]
    @ObservationIgnored private var session = 0
    nonisolated private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "gesture")

    static let title = "Apps"
    static let addButton = "App hinzufügen …"
    static let deleteButton = "Profil löschen …"
    static func deleteConfirmTitle(name: String) -> String { "Profil „\(name)“ löschen?" }
    static func deleteConfirmMessage(name: String) -> String {
        "Die Gesten dieses Profils gehen verloren. In \(name) gelten danach wieder die globalen Gesten."
    }
    static let deleteConfirmButton = "Löschen"
    static let nameLabel = "Name"
    static let emptyNameHint = "Der Name darf nicht leer sein und keine Steuerzeichen enthalten."
    static let addGestureButton = "Geste hinzufügen"
    static let chooseActionButton = "Aktion wählen"
    static let discardButton = "Verwerfen"
    static func overridesCaption(globalTitle: String) -> String { "ersetzt global: \(globalTitle)" }
    static func existingProfileMessage(name: String) -> String {
        "Für \(name) gibt es schon ein Profil. Es ist ausgewählt."
    }
    static let bundledNote = "Mitgeliefertes Profil. Bearbeiten folgt später."
    static let bundledCaption = "mitgeliefert"
    static let emptyListMessage = "Noch keine eigenen Profile. Füge eine App hinzu."
    static let footer = "Die Gesten eines Profils gelten nur in dieser App und ersetzen dort die globale Geste mit denselben Richtungen. Alle anderen globalen Gesten wirken weiter."
    static let pickerMessage = "App für ein App-Profil auswählen"

    init(
        settings: SettingsModel,
        defaults: ActionMap,
        capture: GestureCaptureController,
        picker: any ApplicationPicker,
        bundledProfiles: [ActionProfile],
        appName: @MainActor (String) -> String? = { LauncherAppReader.installedApp(bundleIdentifier: $0)?.name }
    ) {
        self.settings = settings
        self.defaults = defaults
        self.capture = capture
        self.picker = picker
        self.bundledProfiles = bundledProfiles
        var names: [String: String] = [:]
        for profile in bundledProfiles {
            names[profile.bundleIdentifier.lowercased()] = appName(profile.bundleIdentifier) ?? profile.bundleIdentifier
        }
        self.bundledNames = names
        self.selectedID = profiles.first?.id
    }

    // MARK: - Reading

    /// Bundled profiles and the user's profiles, sorted by name. A stored entry whose identifier
    /// is bundled is not listed.
    var profiles: [ProfileItem] {
        let bundledKeys = Set(bundledProfiles.map { $0.bundleIdentifier.lowercased() })
        let bundled = bundledProfiles.map { profile in
            ProfileItem(
                bundleIdentifier: profile.bundleIdentifier,
                name: bundledNames[profile.bundleIdentifier.lowercased()] ?? profile.bundleIdentifier,
                isBundled: true
            )
        }
        let user = settings.settings.appProfiles
            .filter { !bundledKeys.contains($0.key) }
            .map { ProfileItem(bundleIdentifier: $0.bundleIdentifier, name: $0.name, isBundled: false) }
        return (bundled + user).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var selectedProfile: ProfileItem? {
        profiles.first { $0.id == selectedID }
    }

    /// The selected user profile; `nil` for a bundled or no selection.
    private var selectedUserProfile: StoredAppProfile? {
        guard let id = selectedID, !bundledProfiles.contains(where: { $0.bundleIdentifier.lowercased() == id }) else {
            return nil
        }
        return settings.settings.appProfile(forBundleIdentifier: id)
    }

    /// The selected bundled profile; `nil` for a user or no selection.
    private var selectedBundledProfile: ActionProfile? {
        bundledProfiles.first { $0.bundleIdentifier.lowercased() == selectedID }
    }

    /// Editable rows of the selected user profile, in hint order; `[]` otherwise.
    var rows: [GlobalBindingsSettingsModel.Row] {
        guard let id = selectedUserProfile?.key else { return [] }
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
            var label = "\(actionTitle), Geste \(GesturePresentation.accessibilityLabel(for: gesture))"
            if let shortcutText {
                label += ", Kürzel \(shortcutText)"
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

    /// Rows of the selected bundled profile, in hint order; `[]` otherwise.
    var readOnlyRows: [ReadOnlyRow] {
        guard let profile = selectedBundledProfile else { return [] }
        return profile.bindings.actions
            .sorted { Gesture.precedesInHints($0.key, $1.key) }
            .map { gesture, action in
                let title = ActionPresentation.title(for: action)
                let shortcut = ActionPresentation.shortcutText(for: action)
                var label = "\(title), Geste \(GesturePresentation.accessibilityLabel(for: gesture))"
                if let shortcut {
                    label += ", Kürzel \(shortcut)"
                }
                return ReadOnlyRow(gesture: gesture, actionTitle: title, shortcutText: shortcut, accessibilityLabel: label)
            }
    }

    var choiceGroups: [GlobalBindingsSettingsModel.ChoiceGroup] {
        GlobalBindingsSettingsModel.choiceGroups(userShortcuts: settings.userShortcuts)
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

    // MARK: - Gestures

    /// "Geste hinzufügen": records a gesture that has no action yet.
    func startAddingGesture() {
        toggleRecording(for: .newBinding)
    }

    /// Gives the pending gesture its action. Asks first if the profile already uses the action.
    func choosePendingAction(_ reference: ActionReference) {
        guard let gesture = pendingGesture, let id = selectedUserProfile?.key else { return }
        // The gesture may have been taken while it waited (e.g. by a re-recorded row).
        let assignment = GestureAssignment.evaluate(.gesture(gesture), freeIn: settings.settings.appProfileBindings(bundleIdentifier: id))
        if case .accepted = assignment, settings.settings.appProfileReference(for: gesture, bundleIdentifier: id) == nil {
            // Free: continue below.
        } else {
            pendingGesture = nil
            hint = occupiedHint(for: gesture, bundleIdentifier: id, target: .newBinding)
            return
        }
        let others = settings.settings.appProfileGestures(for: reference, bundleIdentifier: id).filter { $0 != gesture }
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
        guard !isRecording, let id = selectedUserProfile?.key else { return }
        guard reference != settings.settings.appProfileReference(for: gesture, bundleIdentifier: id) else { return }
        let others = settings.settings.appProfileGestures(for: reference, bundleIdentifier: id).filter { $0 != gesture }
        if others.isEmpty {
            commit(reference, gesture, target: .row(gesture))
        } else {
            pendingDuplicate = GlobalBindingsSettingsModel.PendingDuplicate(
                gesture: gesture, reference: reference, otherGestures: others, target: .row(gesture)
            )
        }
    }

    func removeBinding(for gesture: GestoGesture) {
        guard !isRecording, let id = selectedUserProfile?.key else { return }
        settings.setAppProfileBinding(nil, for: gesture, bundleIdentifier: id)
        if hint?.target == .row(gesture) {
            hint = nil
        }
    }

    /// Profile rows have no default to return to, so this changes nothing. Kept for the shared row view.
    func resetBinding(for gesture: GestoGesture) {}

    func toggleRecording(for target: Target) {
        if recordingTarget == target {
            cancelRecording()
            return
        }
        guard selectedUserProfile != nil else { return }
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

    /// `true` if the row of `gesture` can be re-drawn: it has a reference with a bound action.
    private func occupiedHint(for gesture: GestoGesture, bundleIdentifier id: String, target: Target) -> GlobalBindingsSettingsModel.Hint {
        let title = settings.settings.appProfileBindings(bundleIdentifier: id).action(for: gesture)
            .map { ActionPresentation.title(for: $0) } ?? GlobalBindingsSettingsModel.missingShortcutCaption
        return GlobalBindingsSettingsModel.Hint(
            target: target,
            text: GlobalBindingsSettingsModel.conflictHint(gesture: gesture.description, actionTitle: title),
            isError: true
        )
    }

    private func canRecord(_ gesture: GestoGesture) -> Bool {
        guard let id = selectedUserProfile?.key,
              let reference = settings.settings.appProfileReference(for: gesture, bundleIdentifier: id) else { return false }
        return settings.settings.boundAction(for: reference) != nil
    }

    private func commit(_ reference: ActionReference, _ gesture: GestoGesture, target: Target) {
        guard let id = selectedUserProfile?.key,
              settings.setAppProfileBinding(reference, for: gesture, bundleIdentifier: id) else { return }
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
        guard let id = selectedUserProfile?.key else {
            hint = GlobalBindingsSettingsModel.Hint(
                target: .newBinding, text: GlobalBindingsSettingsModel.interruptedHint, isError: true
            )
            return
        }
        let assignment = GestureAssignment.evaluate(result, freeIn: settings.settings.appProfileBindings(bundleIdentifier: id))
        switch assignment {
        case .accepted(let gesture):
            // An unknown shortcut still occupies its gesture in the profile.
            if settings.settings.appProfileReference(for: gesture, bundleIdentifier: id) != nil {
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
            hint = GlobalBindingsSettingsModel.refusalHint(assignment, target: .newBinding)
        }
    }

    private func finishReRecording(_ result: GestureCapture, source: GestoGesture) {
        guard let id = selectedUserProfile?.key,
              let reference = settings.settings.appProfileReference(for: source, bundleIdentifier: id),
              let action = settings.settings.boundAction(for: reference) else {
            hint = GlobalBindingsSettingsModel.Hint(target: .row(source), text: GlobalBindingsSettingsModel.interruptedHint, isError: true)
            return
        }
        let title = ActionPresentation.title(for: reference, userShortcuts: settings.userShortcuts)
        let assignment = GestureAssignment.evaluate(
            result,
            for: action,
            replacing: source,
            globalBindings: settings.settings.appProfileBindings(bundleIdentifier: id)
        )
        switch assignment {
        case .accepted(let gesture) where gesture == source:
            hint = GlobalBindingsSettingsModel.Hint(
                target: .row(source),
                text: GlobalBindingsSettingsModel.savedHint(gesture: gesture.description, actionTitle: title),
                isError: false
            )
        case .accepted(let gesture):
            if settings.settings.appProfileReference(for: gesture, bundleIdentifier: id) != nil {
                hint = occupiedHint(for: gesture, bundleIdentifier: id, target: .row(source))
            } else if settings.moveAppProfileBinding(from: source, to: gesture, bundleIdentifier: id) {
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
            hint = GlobalBindingsSettingsModel.refusalHint(assignment, target: .row(source))
        }
    }
}
