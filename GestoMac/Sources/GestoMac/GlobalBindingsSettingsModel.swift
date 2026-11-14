import GestoCore
import Observation
import os

@MainActor
@Observable
final class GlobalBindingsSettingsModel {
    struct Row: Identifiable, Equatable {
        enum State: Equatable { case standard, changed, added, removed, missingShortcut }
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

    private(set) var isRecording = false
    private(set) var hint: Hint?
    private(set) var pendingDuplicate: PendingDuplicate?
    /// Action of the "Neue Geste für" row.
    var newBindingAction: ActionReference = .builtIn(.back)

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let defaults: ActionMap
    @ObservationIgnored private let capture: GestureCaptureController
    @ObservationIgnored private var session = 0
    nonisolated private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "gesture")

    init(settings: SettingsModel, defaults: ActionMap, capture: GestureCaptureController) {
        self.settings = settings
        self.defaults = defaults
        self.capture = capture
    }

    // MARK: - German texts

    static let title = "Global"
    static let addLabel = "Neue Geste für"
    static let recordButton = "Aufnehmen"
    static let cancelButton = "Abbrechen"
    static let removeButton = "Entfernen"
    static let resetButton = "Auf Standard zurücksetzen"
    static let restoreButton = "Wiederherstellen"
    static let moreButton = "Mehr"
    static let resetAllButton = "Alle Gesten auf Standard zurücksetzen …"
    static let resetAllConfirmTitle = "Alle Gesten auf Standard zurücksetzen?"
    static let resetAllConfirmMessage = "Alle geänderten, hinzugefügten und entfernten Gesten gehen verloren. Die Schalter bleiben."
    static let resetAllConfirmButton = "Zurücksetzen"

    static let recordingHint = "Zeichne jetzt die Geste mit gedrückter rechter Maustaste. Escape bricht ab."
    static let noGestureHint = "Keine Geste erkannt. Halte die rechte Maustaste gedrückt und ziehe in mindestens eine Richtung."
    static let tooManyHint = "Zu viele Richtungen (höchstens 8)."
    static let interruptedHint = "Aufnahme abgebrochen, weil die Gestenerkennung gestoppt wurde."
    static let unavailableHint = "Aufnehmen geht nur, während Gesten erkannt werden (Allgemein) und die Berechtigung erteilt ist."

    static func conflictHint(gesture: String, actionTitle: String) -> String {
        "\(gesture) ist bereits belegt mit „\(actionTitle)“. Nichts wurde geändert."
    }

    static func savedHint(gesture: String, actionTitle: String) -> String {
        "Gespeichert: \(gesture) für „\(actionTitle)“."
    }

    static func duplicateTitle(actionTitle: String) -> String {
        "„\(actionTitle)“ hat schon eine Geste"
    }

    static func duplicateMessage(gesture: String, otherGestures: String) -> String {
        "Die Aktion liegt schon auf \(otherGestures). Zusätzlich auf \(gesture) legen? Dann lösen alle diese Gesten sie aus."
    }

    static let duplicateConfirmButton = "Zusätzlich belegen"
    static let duplicateCancelledHint = "Nichts wurde geändert."

    static func changedCaption(defaultTitle: String) -> String {
        "geändert – Standard: \(defaultTitle)"
    }
    static let addedCaption = "hinzugefügt"
    static func removedCaption(defaultTitle: String) -> String {
        "entfernt – Standard: \(defaultTitle)"
    }
    static let missingShortcutCaption = "Kürzel nicht gefunden"

    static let footer = "Wähle für jede Geste eine Aktion. Eine bereits belegte Geste wird abgelehnt. In Apps mit eigenem Profil (z. B. VS Code, Finder) gilt dort die Geste des Profils."

    static let groupActions = "Aktionen"
    static let groupAppMenu = "App-Menü"
    static let groupSystem = "Systemfunktionen"
    static let groupUserShortcuts = "Eigene Kürzel"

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
                defaultTitle = ActionPresentation.title(for: def)
            case .added:
                defaultTitle = nil
            case .removed(let def):
                defaultTitle = ActionPresentation.title(for: def)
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

            var label = "\(actionTitle), Geste \(GesturePresentation.accessibilityLabel(for: g))"
            if let shortcutText {
                label += ", Kürzel \(shortcutText)"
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

    var choiceGroups: [ChoiceGroup] {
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
        if !settings.userShortcuts.isEmpty {
            let shortcutChoices = settings.userShortcuts.map {
                Choice(reference: .userShortcut(id: $0.id), title: $0.title)
            }
            groups.append(ChoiceGroup(id: "userShortcuts", title: Self.groupUserShortcuts, choices: shortcutChoices))
        }

        return groups
    }

    var hasChanges: Bool {
        !settings.globalBindingOverrides.isEmpty
    }

    // MARK: - Mutating

    func setAction(_ reference: ActionReference, for gesture: GestoGesture) {
        guard !isRecording else { return }
        let current = settings.settings.globalReference(for: gesture, defaults: defaults)
        guard reference != current else { return }
        let others = settings.settings.globalGestures(for: reference, defaults: defaults).filter { $0 != gesture }
        if others.isEmpty {
            commit(reference, gesture, target: .row(gesture))
        } else {
            pendingDuplicate = PendingDuplicate(gesture: gesture, reference: reference, otherGestures: others, target: .row(gesture))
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
        settings.resetGlobalBinding(for: gesture)
        if hint?.target == .row(gesture) {
            hint = nil
        }
    }

    func resetAll() {
        guard !isRecording else { return }
        settings.resetAllGlobalBindings()
        hint = nil
    }

    // MARK: - Recording

    func toggleRecording() {
        if isRecording {
            cancelRecording()
            return
        }
        session += 1
        let current = session
        hint = nil
        pendingDuplicate = nil
        let started = capture.beginCapture { [weak self] result in
            self?.finish(result, session: current)
        }
        guard started else {
            isRecording = false
            hint = Hint(target: .newBinding, text: Self.unavailableHint, isError: true)
            return
        }
        isRecording = true
    }

    func cancelRecording() {
        session += 1
        guard isRecording else { return }
        capture.cancelCapture()
        isRecording = false
        hint = nil
    }

    private func finish(_ result: GestureCapture, session current: Int) {
        guard current == session, isRecording else { return }
        isRecording = false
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
            hint = Hint(target: .newBinding, text: Self.noGestureHint, isError: true)
        case .tooManyDirections:
            hint = Hint(target: .newBinding, text: Self.tooManyHint, isError: true)
        case .interrupted:
            hint = Hint(target: .newBinding, text: Self.interruptedHint, isError: true)
        }
    }
}
