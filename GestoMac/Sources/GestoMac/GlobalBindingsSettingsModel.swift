import GestoCore
import Observation
import os

/// The "Bestätigungsgeste" row of the gestures tab (issue #77).
struct QuitConfirmationRow: Equatable {
    let isEnabled: Bool
    let gesture: GestoGesture
    /// Arrows of the confirmation gesture, e.g. "↑↓↑→".
    let gestureText: String
    let accessibilityLabel: String
}

/// Message under the confirmation row (issue #77). `isError` marks refusals in red.
struct QuitConfirmationHint: Equatable {
    let text: String
    let isError: Bool
}

@MainActor
@Observable
final class GlobalBindingsSettingsModel {
    struct Row: Identifiable, Equatable {
        enum State: Equatable { case standard, changed, added, removed, missingShortcut, template }
        let gesture: GestoGesture
        let reference: ActionReference?
        let state: State
        let canResetToDefault: Bool
        let actionTitle: String
        let shortcutText: String?
        let caption: String?
        let switchableAction: GestureAction?
        let accessibilityLabel: String
        var id: String { "global." + gesture.directions.map(\.rawValue).joined(separator: "-") }
        /// Rows the user can re-draw (issue #71). Removed rows are restored first.
        var isRecordable: Bool { state == .standard || state == .changed || state == .added }
    }

    struct Choice: Identifiable, Equatable {
        let reference: ActionReference
        let title: String
        var id: ActionReference { reference }
    }

    struct ChoiceGroup: Identifiable, Equatable {
        let id: String
        let title: String
        let choices: [Choice]
    }

    struct Hint: Equatable {
        enum Target: Hashable { case row(GestoGesture), newBinding }
        let target: Target
        let text: String
        let isError: Bool
    }

    /// A binding that waits for the user's confirmation because the action already has a gesture.
    struct PendingDuplicate: Equatable {
        let gesture: GestoGesture
        let reference: ActionReference
        let otherGestures: [GestoGesture]
        let target: Hint.Target
    }

    /// What the running recording assigns its result to: a row's gesture (issue #71) or the
    /// "Neue Geste für" row (issue #72). `nil` if no recording runs.
    private(set) var recordingTarget: Hint.Target?
    /// `true` while a recording runs. Every edit control is disabled meanwhile.
    /// `true` while the confirmation gesture is being recorded (issue #77). Part of `isRecording`.
    private(set) var isRecordingQuitConfirmation = false
    private(set) var quitConfirmationHint: QuitConfirmationHint?
    var isRecording: Bool { recordingTarget != nil || isRecordingQuitConfirmation }
    private(set) var hint: Hint?
    private(set) var pendingDuplicate: PendingDuplicate?
    /// Action of the "Neue Geste für" row.
    var newBindingAction: ActionReference = .builtIn(.back)

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let defaults: ActionMap
    @ObservationIgnored private let capture: GestureCaptureController
    @ObservationIgnored private let appPicker: any ApplicationPicker
    @ObservationIgnored private var session = 0
    nonisolated private static let logger = Logger(subsystem: "com.gesto.app", category: "gesture")

    init(
        settings: SettingsModel,
        defaults: ActionMap,
        capture: GestureCaptureController,
        appPicker: any ApplicationPicker = OpenPanelApplicationPicker(message: GlobalBindingsSettingsModel.activateAppPickerMessage)
    ) {
        self.settings = settings
        self.defaults = defaults
        self.capture = capture
        self.appPicker = appPicker
    }

    // MARK: - Texts

    static let title = "Global"
    static var addLabel: String { Localization.text(de: "Neue Geste für", en: "New gesture for") }
    static var recordButton: String { Localization.text(de: "Aufnehmen", en: "Record") }
    static var cancelButton: String { Localization.text(de: "Abbrechen", en: "Cancel") }
    static var removeButton: String { Localization.text(de: "Entfernen", en: "Remove") }
    static var resetButton: String { Localization.text(de: "Auf Standard zurücksetzen", en: "Reset to Default") }
    static var restoreButton: String { Localization.text(de: "Wiederherstellen", en: "Restore") }
    static var activateTemplateButton: String { Localization.text(de: "Aktivieren", en: "Activate") }
    static var moreButton: String { Localization.text(de: "Mehr", en: "More") }
    static var resetAllButton: String {
        Localization.text(
            de: "Alle Gesten auf Standard zurücksetzen …",
            en: "Reset All Gestures to Default …"
        )
    }
    static var resetAllConfirmTitle: String {
        Localization.text(
            de: "Alle Gesten auf Standard zurücksetzen?",
            en: "Reset all gestures to default?"
        )
    }
    static var resetAllConfirmMessage: String {
        Localization.text(
            de: "Alle geänderten, hinzugefügten und entfernten Gesten gehen verloren. Die Schalter bleiben.",
            en: "All changed, added and removed gestures will be lost. The switches stay as they are."
        )
    }
    static var resetAllConfirmButton: String { Localization.text(de: "Zurücksetzen", en: "Reset") }

    /// Shown while a binding's gesture is recorded; names the trigger the user chose (issue #279).
    static func recordingHint(for trigger: GestureTrigger) -> String {
        Localization.text(
            de: "Zeichne jetzt die Geste: \(trigger.howTo) Escape bricht ab.",
            en: "Now draw the gesture: \(trigger.howTo) Escape cancels."
        )
    }

    /// Shown when the recorded stroke had no gesture; names the trigger the user chose (issue #279).
    static func noGestureHint(for trigger: GestureTrigger) -> String {
        Localization.text(de: "Keine Geste erkannt. \(trigger.howTo)", en: "No gesture recognized. \(trigger.howTo)")
    }

    /// The recording hint for the trigger in use (issue #279).
    var recordingPrompt: String { Self.recordingHint(for: settings.gestureTrigger) }
    static var tooManyHint: String {
        Localization.text(
            de: "Zu viele Richtungen (höchstens 8).",
            en: "Too many directions (at most 8)."
        )
    }
    static var interruptedHint: String {
        Localization.text(
            de: "Aufnahme abgebrochen, weil die Gestenerkennung gestoppt wurde.",
            en: "Recording cancelled because gesture recognition was stopped."
        )
    }
    static var unavailableHint: String {
        Localization.text(
            de: "Aufnehmen geht nur, während Gesten erkannt werden (Allgemein) und die Berechtigung erteilt ist.",
            en: "Recording only works while gestures are recognized (General) and the permission is granted."
        )
    }

    static var quitConfirmationTitle: String { Localization.text(de: "Bestätigungsgeste", en: "Confirmation Gesture") }
    static var quitConfirmationCaption: String {
        Localization.text(
            de: "Nach „App beenden“ beendet erst diese Geste die App. Jeder andere Strich, ein Klick ohne Strich oder ein App-Wechsel bricht ab.",
            en: "After “Quit App”, only this gesture quits the app. Any other stroke, a click without a stroke or switching apps cancels."
        )
    }
    static var quitConfirmationRecordButton: String { Localization.text(de: "Neu aufnehmen", en: "Record Again") }

    static func quitConfirmationSameAsQuitHint(gesture: String) -> String {
        Localization.text(
            de: "\(gesture) beendet schon die App. Wähle eine andere Bestätigungsgeste.",
            en: "\(gesture) already quits the app. Choose a different confirmation gesture."
        )
    }

    static func quitGestureSameAsConfirmationHint(gesture: String) -> String {
        Localization.text(
            de: "\(gesture) ist als Bestätigungsgeste für „App beenden“ festgelegt.",
            en: "\(gesture) is set as the confirmation gesture for “Quit App”."
        )
    }

    static func quitConfirmationMovedHint(gesture: String) -> String {
        Localization.text(
            de: "Bestätigungsgeste ist jetzt \(gesture), weil „App beenden“ ihre Geste zurückbekommen hat.",
            en: "The confirmation gesture is now \(gesture) because “Quit App” got its gesture back."
        )
    }

    static var quitConfirmationDisabledHint: String {
        Localization.text(
            de: "Bestätigung ist ausgeschaltet, weil ihre Geste jetzt auch „App beenden“ auslöst.",
            en: "Confirmation is off because its gesture now also triggers “Quit App”."
        )
    }

    static func quitConfirmationSavedHint(gesture: String) -> String {
        Localization.text(
            de: "Gespeichert: \(gesture) bestätigt „App beenden“.",
            en: "Saved: \(gesture) confirms “Quit App”."
        )
    }

    static func quitConfirmationAccessibilityLabel(gesture: GestoGesture, isEnabled: Bool) -> String {
        Localization.text(
            de: "Bestätigungsgeste \(GesturePresentation.accessibilityLabel(for: gesture)), \(isEnabled ? "an" : "aus")",
            en: "Confirmation gesture \(GesturePresentation.accessibilityLabel(for: gesture)), \(isEnabled ? "on" : "off")"
        )
    }

    static func conflictHint(gesture: String, actionTitle: String) -> String {
        Localization.text(
            de: "\(gesture) ist bereits belegt mit „\(actionTitle)“. Nichts wurde geändert.",
            en: "\(gesture) is already assigned to “\(actionTitle)”. Nothing was changed."
        )
    }

    static func sameActionHint(gesture: String, actionTitle: String) -> String {
        Localization.text(
            de: "\(gesture) löst „\(actionTitle)“ schon aus. Nichts wurde geändert.",
            en: "\(gesture) already triggers “\(actionTitle)”. Nothing was changed."
        )
    }

    /// The hint for a refused or interrupted assignment; `nil` for `.accepted`. Shared by the global
    /// list and the app profiles (issue #73), so both explain a refusal the same way.
    static func refusalHint(_ assignment: GestureAssignment, target: Hint.Target, trigger: GestureTrigger) -> Hint? {
        switch assignment {
        case .accepted:
            nil
        case .noGesture:
            Hint(target: target, text: Self.noGestureHint(for: trigger), isError: true)
        case .tooManyDirections:
            Hint(target: target, text: tooManyHint, isError: true)
        case .interrupted:
            Hint(target: target, text: interruptedHint, isError: true)
        case .conflict(let gesture, let existing):
            Hint(target: target, text: conflictHint(gesture: gesture.description, actionTitle: ActionPresentation.title(for: existing)), isError: true)
        }
    }

    static func savedHint(gesture: String, actionTitle: String) -> String {
        Localization.text(
            de: "Gespeichert: \(gesture) für „\(actionTitle)“.",
            en: "Saved: \(gesture) for “\(actionTitle)”."
        )
    }

    static func recordAccessibilityLabel(gesture: GestoGesture) -> String {
        Localization.text(
            de: "Geste \(GesturePresentation.accessibilityLabel(for: gesture)) neu aufnehmen",
            en: "Record gesture \(GesturePresentation.accessibilityLabel(for: gesture)) again"
        )
    }

    static var cancelRecordingAccessibilityLabel: String {
        Localization.text(
            de: "Aufnahme abbrechen",
            en: "Cancel recording"
        )
    }

    static func duplicateTitle(actionTitle: String) -> String {
        Localization.text(de: "„\(actionTitle)“ hat schon eine Geste", en: "“\(actionTitle)” already has a gesture")
    }

    static func duplicateMessage(gesture: String, otherGestures: String) -> String {
        Localization.text(
            de: "Die Aktion liegt schon auf \(otherGestures). Zusätzlich auf \(gesture) legen? Dann lösen alle diese Gesten sie aus.",
            en: "The action is already on \(otherGestures). Also assign it to \(gesture)? Then all of these gestures trigger it."
        )
    }

    static var duplicateConfirmButton: String { Localization.text(de: "Zusätzlich belegen", en: "Assign Additionally") }
    static var duplicateCancelledHint: String {
        Localization.text(
            de: "Nichts wurde geändert.",
            en: "Nothing was changed."
        )
    }

    static func changedCaption(defaultTitle: String) -> String {
        Localization.text(de: "geändert – Standard: \(defaultTitle)", en: "changed – default: \(defaultTitle)")
    }
    static var addedCaption: String { Localization.text(de: "hinzugefügt", en: "added") }
    static func removedCaption(defaultTitle: String) -> String {
        Localization.text(de: "entfernt – Standard: \(defaultTitle)", en: "removed – default: \(defaultTitle)")
    }
    static func templateCaption(title: String) -> String {
        Localization.text(de: "Vorlage: \(title) (aus)", en: "Template: \(title) (off)")
    }
    static var missingShortcutCaption: String {
        Localization.text(
            de: "Kürzel nicht gefunden",
            en: "Shortcut not found"
        )
    }

    static var footer: String {
        Localization.text(
            de: "Wähle für jede Geste eine Aktion oder zeichne sie mit „Aufnehmen“ neu. Eine bereits belegte Geste wird abgelehnt. In Apps mit eigenem Profil (z. B. VS Code, Finder) gilt dort die Geste des Profils.",
            en: "Choose an action for each gesture or draw it again with “Record”. A gesture that is already assigned is rejected. In apps with their own profile (e.g. VS Code, Finder), the profile’s gesture applies there."
        )
    }

    static var groupActions: String { Localization.text(de: "Aktionen", en: "Actions") }
    static var groupAppMenu: String { Localization.text(de: "App-Menü", en: "App Menu") }
    static var groupSystem: String { Localization.text(de: "Systemfunktionen", en: "System Functions") }
    static var groupUserShortcuts: String { Localization.text(de: "Eigene Kürzel", en: "Custom Shortcuts") }
    /// Action-menu entry that records a new shortcut and binds it to the gesture (issue #75).
    static var newUserShortcutTitle: String {
        Localization.text(
            de: "Eigenes Tastenkürzel aufnehmen…",
            en: "Record Custom Shortcut…"
        )
    }
    /// Action-menu entry that opens a file dialog to choose an app to activate (issue #80).
    static var activateAppMenuTitle: String { Localization.text(de: "App aktivieren…", en: "Activate App…") }
    /// Prompt shown in the open panel when choosing an app to activate (issue #80).
    static var activateAppPickerMessage: String {
        Localization.text(
            de: "App zum Aktivieren auswählen",
            en: "Choose an app to activate"
        )
    }

    // MARK: - Reading

    var rows: [Row] {
        let entries = settings.settings.globalBindingEntries(defaults: defaults)
        let userShortcuts = settings.userShortcuts
        return entries.map { entry in
            let g = entry.gesture
            let ref = entry.reference
            let actionTitle: String
            let defaultTitle: String?
            switch entry.origin {
            case .standard:
                defaultTitle = nil
            case .changed(let def):
                defaultTitle = ActionPresentation.title(for: def, userShortcuts: userShortcuts)
            case .added:
                defaultTitle = nil
            case .removed(let def):
                defaultTitle = ActionPresentation.title(for: def, userShortcuts: userShortcuts)
            }

            if let ref {
                actionTitle = ActionPresentation.title(for: ref, userShortcuts: userShortcuts)
            } else if let defaultTitle {
                actionTitle = defaultTitle
            } else {
                actionTitle = ""
            }

            let state: Row.State
            let caption: String?
            if case .userShortcut(let id) = ref, !userShortcuts.contains(where: { $0.id == id }) {
                state = .missingShortcut
                caption = Self.missingShortcutCaption
            } else {
                switch entry.origin {
                case .standard:
                    state = .standard
                    caption = nil
                case .changed:
                    state = .changed
                    caption = defaultTitle.map(Self.changedCaption)
                case .added:
                    state = .added
                    caption = Self.addedCaption
                case .removed:
                    state = .removed
                    caption = defaultTitle.map(Self.removedCaption)
                }
            }

            let shortcutText: String? = ref.flatMap {
                settings.settings.boundAction(for: $0).flatMap(ActionPresentation.shortcutText(for:))
            }

            let switchableAction: GestureAction?
            if case .builtIn(let a) = ref {
                switchableAction = a
            } else {
                switchableAction = nil
            }

            var label = Localization.text(
                de: "\(actionTitle), Geste \(GesturePresentation.accessibilityLabel(for: g))",
                en: "\(actionTitle), gesture \(GesturePresentation.accessibilityLabel(for: g))"
            )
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

            return Row(
                gesture: g,
                reference: ref,
                state: state,
                canResetToDefault: canResetToDefault,
                actionTitle: actionTitle,
                shortcutText: shortcutText,
                caption: caption,
                switchableAction: switchableAction,
                accessibilityLabel: label
            )
        }
    }

    /// Corner button of a gesture card (issue #95).
    enum CardCornerAction: Equatable { case resetToDefault, remove }

    /// Entries of a card's action menu. `.disabled` replaces the per-action switch (issue #95).
    enum ActionMenuItem: Hashable { case action(ActionReference), disabled }

    /// One gesture card of the grid (issue #95). Built from `Row`; views read only these values.
    struct Card: Identifiable, Equatable {
        let row: Row
        let gestureSymbols: String
        let gestureName: String
        let cornerAction: CardCornerAction
        let isActionDisabled: Bool
        /// `nil` for removed rows, which have no menu.
        let menuSelection: ActionMenuItem?
        let menuTitle: String
        let accessibilityLabel: String
        var id: String { row.id }
    }

    static var disabledMenuTitle: String { Localization.text(de: "Deaktiviert", en: "Disabled") }
    static var reRecordMenuTitle: String { Localization.text(de: "Geste neu aufnehmen", en: "Record Gesture Again") }
    static var newCardTitle: String { Localization.text(de: "Neue Geste", en: "New Gesture") }
    static let newCardSymbol = "plus"
    static let gridSectionSymbol = "hand.draw"
    static let quitConfirmationSectionSymbol = "checkmark.shield"

    /// "Aktion (deaktiviert)"
    static func disabledMenuLabel(actionTitle: String) -> String {
        Localization.text(de: "\(actionTitle) (deaktiviert)", en: "\(actionTitle) (disabled)")
    }

    /// "Hoch auf Standard zurücksetzen"
    static func resetCardAccessibilityLabel(gestureName: String) -> String {
        Localization.text(de: "\(gestureName) auf Standard zurücksetzen", en: "Reset \(gestureName) to default")
    }

    /// "Geste Hoch entfernen"
    static func removeCardAccessibilityLabel(gestureName: String) -> String {
        Localization.text(de: "Geste \(gestureName) entfernen", en: "Remove gesture \(gestureName)")
    }

    /// "Hoch: Zurück, Kürzel ⌘[, deaktiviert"
    static func cardAccessibilityLabel(gestureName: String, row: Row, isDisabled: Bool) -> String {
        var label = "\(gestureName): \(row.actionTitle)"
        if let shortcut = row.shortcutText { label += Localization.text(de: ", Kürzel \(shortcut)", en: ", shortcut \(shortcut)") }
        if let caption = row.caption { label += ", \(caption)" }
        if isDisabled { label += Localization.text(de: ", deaktiviert", en: ", disabled") }
        return label
    }

    /// `.resetToDefault` for a changed or removed default gesture, otherwise `.remove`.
    static func cornerAction(for row: Row) -> CardCornerAction {
        row.canResetToDefault || row.state == .removed ? .resetToDefault : .remove
    }

    /// Removing and resetting discard a binding, so they ask first. Restoring a removed default needs no
    /// question: it only brings the default back (issue #95).
    static func cornerActionNeedsConfirmation(_ action: CardCornerAction, for row: Row) -> Bool {
        switch action {
        case .remove: true
        case .resetToDefault: row.state != .removed
        }
    }

    static var cardRemoveConfirmTitle: String { Localization.text(de: "Geste entfernen?", en: "Remove gesture?") }
    static var cardResetConfirmTitle: String {
        Localization.text(
            de: "Auf Standard zurücksetzen?",
            en: "Reset to default?"
        )
    }
    static var cardResetConfirmButton: String { Localization.text(de: "Zurücksetzen", en: "Reset") }
    static var removedCardLabel: String { Localization.text(de: "entfernt", en: "removed") }
    static var removeCardHelpText: String { Localization.text(de: "Geste entfernen", en: "Remove Gesture") }
    static var cardResetConfirmMessage: String {
        Localization.text(
            de: "Die eigene Belegung dieser Geste geht verloren.",
            en: "The custom assignment of this gesture will be lost."
        )
    }
    static var cardAddedRemoveConfirmMessage: String {
        Localization.text(
            de: "Die Geste verschwindet und muss danach neu aufgenommen werden.",
            en: "The gesture disappears and has to be recorded again afterwards."
        )
    }
    static var cardStandardRemoveConfirmMessage: String {
        Localization.text(
            de: "Die Geste hat danach keine Aktion mehr. Mit ↺ auf der Karte lässt sie sich wiederherstellen.",
            en: "The gesture will then have no action. You can restore it with ↺ on the card."
        )
    }

    /// `cards` without those that `query` rules out, in the same order (issue #177). An empty query keeps
    /// every card. Runs when the search text changes and when the grid renders, never per pointer event.
    func cards(matching query: GestureSearchQuery) -> [Card] {
        let all = cards
        guard !query.isEmpty else { return all }
        return all.filter { query.matches(gesture: $0.row.gesture, actionTitle: $0.row.actionTitle) }
    }

    /// One card per row, in the order of `rows`. The grid calls this once per body.
    var cards: [Card] {
        rows.map { row in
            let isDisabled = row.switchableAction.map { !settings.isActionEnabled($0) } ?? false
            let menuSelection: ActionMenuItem?
            if row.state == .removed {
                menuSelection = nil
            } else if isDisabled {
                menuSelection = .disabled
            } else {
                menuSelection = row.reference.map { .action($0) }
            }
            let gestureName = GesturePresentation.readableName(for: row.gesture)
            return Card(
                row: row,
                gestureSymbols: row.gesture.description,
                gestureName: gestureName,
                cornerAction: Self.cornerAction(for: row),
                isActionDisabled: isDisabled,
                menuSelection: menuSelection,
                menuTitle: isDisabled ? Self.disabledMenuLabel(actionTitle: row.actionTitle) : row.actionTitle,
                accessibilityLabel: Self.cardAccessibilityLabel(gestureName: gestureName, row: row, isDisabled: isDisabled)
            )
        }
    }

    /// Applies a menu choice of a card. Ignored while recording (issue #95).
    func selectMenuItem(_ item: ActionMenuItem, for gesture: GestoGesture) {
        guard !isRecording else { return }
        guard let row = rows.first(where: { $0.gesture == gesture }) else { return }
        switch item {
        case .disabled:
            guard let action = row.switchableAction else { return }
            settings.setAction(action, enabled: false)
        case .action(let reference):
            if let action = row.switchableAction, reference.matches(row.reference), !settings.isActionEnabled(action) {
                settings.setAction(action, enabled: true)
            } else {
                setAction(reference, for: gesture)
            }
        }
    }

    /// Runs the corner button of a card. Ignored while recording (issue #95).
    func performCornerAction(_ action: CardCornerAction, for gesture: GestoGesture) {
        switch action {
        case .resetToDefault: resetBinding(for: gesture)
        case .remove: removeBinding(for: gesture)
        }
    }

    var choiceGroups: [ChoiceGroup] { Self.choiceGroups(userShortcuts: settings.userShortcuts) }

    /// The action picker's choices: built-in actions, app menu, system functions and the given user
    /// shortcuts. Shared with the app profiles (issue #73).
    static func choiceGroups(userShortcuts: [UserShortcut]) -> [ChoiceGroup] {
        var groups: [ChoiceGroup] = []

        // 1. Actions (built-in without openAppMenu)
        let actionChoices = GestureAction.allCases
            .filter { $0 != .openAppMenu }
            .map { Choice(reference: .builtIn($0), title: ActionPresentation.title(for: $0)) }
        groups.append(ChoiceGroup(id: "actions", title: Self.groupActions, choices: actionChoices))

        // 2. App menu
        let appMenuChoices = [
            Choice(reference: .builtIn(.openAppMenu), title: ActionPresentation.title(for: .openAppMenu))
        ]
        groups.append(ChoiceGroup(id: "appMenu", title: Self.groupAppMenu, choices: appMenuChoices))

        // 3. System functions
        let systemChoices = SystemFunction.allCases.map {
            Choice(reference: .system($0), title: ActionPresentation.title(for: $0))
        }
        groups.append(ChoiceGroup(id: "system", title: Self.groupSystem, choices: systemChoices))

        // 4. User shortcuts (if any)
        if !userShortcuts.isEmpty {
            let shortcutChoices = userShortcuts.map {
                Choice(reference: .userShortcut(id: $0.id), title: $0.title)
            }
            groups.append(ChoiceGroup(id: "userShortcuts", title: Self.groupUserShortcuts, choices: shortcutChoices))
        }

        return groups
    }

    var hasChanges: Bool {
        !settings.globalBindingOverrides.isEmpty
    }

    var newBindingTitle: String {
        ActionPresentation.title(for: newBindingAction, userShortcuts: settings.userShortcuts)
    }

    // MARK: - Mutating

    func setAction(_ reference: ActionReference, for gesture: GestoGesture) {
        guard !isRecording else { return }
        let current = settings.settings.globalReference(for: gesture, defaults: defaults)
        guard !reference.matches(current) else { return }
        if conflictsWithQuitConfirmation(reference, gesture: gesture) {
            hint = Hint(target: .row(gesture), text: Self.quitGestureSameAsConfirmationHint(gesture: gesture.description), isError: true)
            return
        }
        let others = settings.settings.globalGestures(for: reference, defaults: defaults).filter { $0 != gesture }
        if others.isEmpty {
            commit(reference, gesture, target: .row(gesture))
        } else {
            pendingDuplicate = PendingDuplicate(gesture: gesture, reference: reference, otherGestures: others, target: .row(gesture))
        }
    }

    func pickAppToActivate(for gesture: GestoGesture) {
        pickApp(target: .row(gesture)) { [weak self] app in
            self?.setAction(.activateApp(app), for: gesture)
        }
    }

    func pickAppForNewBinding() {
        pickApp(target: .newBinding) { [weak self] app in
            self?.newBindingAction = .activateApp(app)
        }
    }

    private func pickApp(target: Hint.Target, onPicked: @escaping @MainActor (LauncherApp) -> Void) {
        guard !isRecording else { return }
        appPicker.pickApplication { [weak self] result in
            guard let self, !self.isRecording else { return }
            switch result {
            case .cancelled:
                break
            case .invalid:
                self.hint = Hint(target: target, text: AppMenuSettingsModel.invalidAppMessage, isError: true)
            case .picked(let app):
                onPicked(app)
            }
        }
    }

    private func commit(_ reference: ActionReference, _ gesture: GestoGesture, target: Hint.Target) {
        settings.setGlobalBinding(reference, for: gesture, defaults: defaults)
        let actionTitle = ActionPresentation.title(for: reference, userShortcuts: settings.userShortcuts)
        hint = Hint(target: target, text: Self.savedHint(gesture: gesture.description, actionTitle: actionTitle), isError: false)
        Self.logger.info("Recorded \(gesture.description, privacy: .private) for global action")
    }

    func confirmDuplicate() {
        guard let p = pendingDuplicate else { return }
        pendingDuplicate = nil
        commit(p.reference, p.gesture, target: p.target)
    }

    func cancelDuplicate() {
        guard let p = pendingDuplicate else { return }
        pendingDuplicate = nil
        hint = Hint(target: p.target, text: Self.duplicateCancelledHint, isError: false)
    }

    func removeBinding(for gesture: GestoGesture) {
        guard !isRecording else { return }
        settings.setGlobalBinding(nil, for: gesture, defaults: defaults)
        if hint?.target == .row(gesture) {
            hint = nil
        }
    }

    func resetBinding(for gesture: GestoGesture) {
        guard !isRecording else { return }
        let before = settings.quitConfirmation
        settings.resetGlobalBinding(for: gesture)
        reportQuitConfirmationMove(from: before)
        if hint?.target == .row(gesture) {
            hint = nil
        }
    }

    /// Tells the user when a reset moved the confirmation gesture (issue #95 review): the hint names the new gesture.
    private func reportQuitConfirmationMove(from before: QuitConfirmation) {
        let after = settings.quitConfirmation
        if after.gesture != before.gesture {
            quitConfirmationHint = QuitConfirmationHint(
                text: Self.quitConfirmationMovedHint(gesture: after.gesture.description),
                isError: false
            )
        } else if before.isEnabled, !after.isEnabled {
            quitConfirmationHint = QuitConfirmationHint(text: Self.quitConfirmationDisabledHint, isError: false)
        }
    }

    func resetAll() {
        guard !isRecording else { return }
        let before = settings.quitConfirmation
        settings.resetAllGlobalBindings()
        reportQuitConfirmationMove(from: before)
        hint = nil
    }

    // MARK: - Recording

    /// Records a new gesture for `newBindingAction`, or cancels that recording (issue #72).
    func toggleRecording() { toggleRecording(for: .newBinding) }

    /// Starts recording for `target`, or cancels if `target` is the one recording. A row whose
    /// gesture cannot be re-drawn (removed, unknown shortcut, no binding) starts nothing.
    func toggleRecording(for target: Hint.Target) {
        if recordingTarget == target {
            cancelRecording()
            return
        }
        // One capture at a time: a row recording replaces a running confirmation recording (issue #77).
        if isRecordingQuitConfirmation {
            cancelRecording()
        }
        if case .row(let g) = target, !canRecord(g) {
            return
        }
        session += 1
        let current = session
        hint = nil
        pendingDuplicate = nil
        quitConfirmationHint = nil
        let started = capture.beginCapture { [weak self] result in
            self?.finish(result, target: target, session: current)
        }
        guard started else {
            recordingTarget = nil
            hint = Hint(target: target, text: Self.unavailableHint, isError: true)
            return
        }
        recordingTarget = target
    }

    func cancelRecording() {
        session += 1
        guard isRecording else { return }
        capture.cancelCapture()
        recordingTarget = nil
        isRecordingQuitConfirmation = false
        hint = nil
        quitConfirmationHint = nil
    }

    // MARK: - Quit confirmation (issue #77)

    /// The confirmation row, read from the settings so SwiftUI tracks changes.
    var quitConfirmationRow: QuitConfirmationRow {
        let confirmation = settings.quitConfirmation
        return QuitConfirmationRow(
            isEnabled: confirmation.isEnabled,
            gesture: confirmation.gesture,
            gestureText: confirmation.gesture.description,
            accessibilityLabel: Self.quitConfirmationAccessibilityLabel(
                gesture: confirmation.gesture,
                isEnabled: confirmation.isEnabled
            )
        )
    }

    /// The gesture of the "App beenden" row, after which the confirmation row sits. `nil` if the
    /// quit action has no global gesture; the row then goes to the end of the list.
    var quitConfirmationAnchor: GestoGesture? {
        rows.first { $0.reference == .builtIn(.quitApp) }?.gesture
    }

    func setQuitConfirmationEnabled(_ enabled: Bool) {
        guard !isRecording else { return }
        settings.setQuitConfirmationEnabled(enabled)
        quitConfirmationHint = nil
    }

    /// Starts or stops recording the confirmation gesture. Shares the capture with the rows, so a
    /// running row recording is cancelled first. Nothing starts while the confirmation is off.
    func toggleQuitConfirmationRecording() {
        if isRecordingQuitConfirmation {
            cancelRecording()
            return
        }
        if recordingTarget != nil {
            cancelRecording()
        }
        guard settings.quitConfirmation.isEnabled else { return }
        session += 1
        let current = session
        hint = nil
        pendingDuplicate = nil
        quitConfirmationHint = nil
        let started = capture.beginCapture { [weak self] result in
            self?.finishQuitConfirmation(result, session: current)
        }
        guard started else {
            quitConfirmationHint = QuitConfirmationHint(text: Self.unavailableHint, isError: true)
            return
        }
        isRecordingQuitConfirmation = true
    }

    private func finishQuitConfirmation(_ result: GestureCapture, session current: Int) {
        guard current == session, isRecordingQuitConfirmation else { return }
        isRecordingQuitConfirmation = false
        switch result {
        case .click:
            quitConfirmationHint = QuitConfirmationHint(text: Self.noGestureHint(for: settings.gestureTrigger), isError: true)
        case .overflow:
            quitConfirmationHint = QuitConfirmationHint(text: Self.tooManyHint, isError: true)
        case .interrupted:
            quitConfirmationHint = QuitConfirmationHint(text: Self.interruptedHint, isError: true)
        case .gesture(let gesture):
            switch settings.setQuitConfirmationGesture(gesture, defaults: defaults) {
            case nil:
                quitConfirmationHint = QuitConfirmationHint(
                    text: Self.quitConfirmationSavedHint(gesture: gesture.description),
                    isError: false
                )
            case .emptyGesture:
                quitConfirmationHint = QuitConfirmationHint(text: Self.noGestureHint(for: settings.gestureTrigger), isError: true)
            case .tooManyDirections:
                quitConfirmationHint = QuitConfirmationHint(text: Self.tooManyHint, isError: true)
            case .sameAsQuitGesture(let quitGesture):
                quitConfirmationHint = QuitConfirmationHint(
                    text: Self.quitConfirmationSameAsQuitHint(gesture: quitGesture.description),
                    isError: true
                )
            }
        }
    }

    private func conflictsWithQuitConfirmation(_ reference: ActionReference, gesture: GestoGesture) -> Bool {
        reference == .builtIn(.quitApp) && gesture == settings.quitConfirmation.gesture
    }

    /// `true` if the row of `gesture` can be re-drawn: it has an effective reference with a bound action.
    func canRecord(_ gesture: GestoGesture) -> Bool {
        guard let ref = settings.settings.globalReference(for: gesture, defaults: defaults) else { return false }
        return settings.settings.boundAction(for: ref) != nil
    }

    private func finish(_ result: GestureCapture, target: Hint.Target, session current: Int) {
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
        let ref = newBindingAction
        guard let action = settings.settings.boundAction(for: ref) else {
            hint = Hint(target: .newBinding, text: Self.interruptedHint, isError: true)
            return
        }
        let assignment = GestureAssignment.evaluate(
            result,
            for: action,
            globalBindings: settings.globalBindings(defaults: defaults)
        )
        switch assignment {
        case .accepted(let gesture):
            if conflictsWithQuitConfirmation(ref, gesture: gesture) {
                hint = Hint(target: .newBinding, text: Self.quitGestureSameAsConfirmationHint(gesture: gesture.description), isError: true)
                return
            }
            if settings.settings.globalReference(for: gesture, defaults: defaults) == ref {
                let actionTitle = ActionPresentation.title(for: ref, userShortcuts: settings.userShortcuts)
                hint = Hint(target: .newBinding, text: Self.savedHint(gesture: gesture.description, actionTitle: actionTitle), isError: false)
                return
            }
            let others = settings.settings.globalGestures(for: ref, defaults: defaults).filter { $0 != gesture }
            if others.isEmpty {
                commit(ref, gesture, target: .newBinding)
            } else {
                pendingDuplicate = PendingDuplicate(gesture: gesture, reference: ref, otherGestures: others, target: .newBinding)
            }
        case .conflict(let gesture, let existing):
            hint = Hint(
                target: .newBinding,
                text: Self.conflictHint(gesture: gesture.description, actionTitle: ActionPresentation.title(for: existing)),
                isError: true
            )
        case .noGesture:
            hint = Hint(target: .newBinding, text: Self.noGestureHint(for: settings.gestureTrigger), isError: true)
        case .tooManyDirections:
            hint = Hint(target: .newBinding, text: Self.tooManyHint, isError: true)
        case .interrupted:
            hint = Hint(target: .newBinding, text: Self.interruptedHint, isError: true)
        }
    }

    private func finishReRecording(_ result: GestureCapture, source: GestoGesture) {
        guard let reference = settings.settings.globalReference(for: source, defaults: defaults),
              let action = settings.settings.boundAction(for: reference) else {
            hint = Hint(target: .row(source), text: Self.interruptedHint, isError: true)
            return
        }
        let title = ActionPresentation.title(for: reference, userShortcuts: settings.userShortcuts)
        switch GestureAssignment.evaluate(result, for: action, replacing: source, globalBindings: settings.globalBindings(defaults: defaults)) {
        case .accepted(let g) where g == source:
            hint = Hint(target: .row(source), text: Self.savedHint(gesture: g.description, actionTitle: title), isError: false)
        case .accepted(let g):
            if let occupied = settings.settings.globalReference(for: g, defaults: defaults) {
                if occupied == reference {
                    hint = Hint(target: .row(source), text: Self.sameActionHint(gesture: g.description, actionTitle: title), isError: true)
                } else {
                    let occupiedTitle = ActionPresentation.title(for: occupied, userShortcuts: settings.userShortcuts)
                    hint = Hint(target: .row(source), text: Self.conflictHint(gesture: g.description, actionTitle: occupiedTitle), isError: true)
                }
            } else if conflictsWithQuitConfirmation(reference, gesture: g) {
                hint = Hint(target: .row(source), text: Self.quitGestureSameAsConfirmationHint(gesture: g.description), isError: true)
            } else {
                let moved = settings.moveGlobalBinding(from: source, to: g, defaults: defaults)
                if moved {
                    hint = Hint(target: .row(g), text: Self.savedHint(gesture: g.description, actionTitle: title), isError: false)
                    Self.logger.info("Re-recorded \(source.description, privacy: .private) as \(g.description, privacy: .private)")
                } else {
                    hint = Hint(target: .row(source), text: Self.interruptedHint, isError: true)
                }
            }
        case .conflict(let g, let existing):
            hint = Hint(target: .row(source), text: Self.conflictHint(gesture: g.description, actionTitle: ActionPresentation.title(for: existing)), isError: true)
        case .noGesture:
            hint = Hint(target: .row(source), text: Self.noGestureHint(for: settings.gestureTrigger), isError: true)
        case .tooManyDirections:
            hint = Hint(target: .row(source), text: Self.tooManyHint, isError: true)
        case .interrupted:
            hint = Hint(target: .row(source), text: Self.interruptedHint, isError: true)
        }
    }
}
