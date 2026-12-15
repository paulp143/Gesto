import Foundation
import GestoCore
import Observation

/// State of the "Eigene Tastenkürzel" section in the gestures tab (issue #75): list, draft row,
/// key recording, hints and delete confirmation. Key capture runs only while recording.
@MainActor
@Observable
final class UserShortcutsSettingsModel {
    struct Row: Identifiable, Equatable {
        let id: String
        let title: String
        /// "⇧⌘R"
        let keysText: String
        /// "Auf 1 Geste" / "Auf 3 Gesten"; `nil` when unbound.
        let usageText: String?
        let accessibilityLabel: String
    }

    enum Target: Hashable {
        case draft
        case row(String)
    }

    struct Hint: Equatable {
        let target: Target
        let text: String
        let isError: Bool
    }

    struct PendingDeletion: Equatable {
        let id: String
        let title: String
        let usageCount: Int
    }

    // German UI strings
    static var sectionTitle: String { Localization.text(de: "Eigene Tastenkürzel", en: "Custom Keyboard Shortcuts") }
    static var footer: String {
        Localization.text(
            de: "Lege ein Kürzel an, indem du die Tasten drückst, und gib ihm einen Namen. Der Name erscheint in der Hilfeleiste. Wähle das Kürzel danach bei einer Geste unter „Eigene Kürzel“ aus.",
            en: "Create a shortcut by pressing its keys and give it a name. The name appears in the help bar. Then choose the shortcut for a gesture under “Custom Shortcuts”."
        )
    }
    static var emptyText: String { Localization.text(de: "Noch keine eigenen Kürzel.", en: "No custom shortcuts yet.") }
    static let namePlaceholder = "Name"
    static var recordTitle: String { Localization.text(de: "Kürzel aufnehmen", en: "Record Shortcut") }
    static var recordingTitle: String { Localization.text(de: "Tasten drücken …", en: "Press keys …") }
    static var recordingPrompt: String {
        Localization.text(
            de: "Drücke jetzt die Tastenkombination. Escape bricht ab.",
            en: "Now press the key combination. Escape cancels."
        )
    }
    static var recordingUnavailable: String {
        Localization.text(
            de: "Die Aufnahme konnte nicht starten.",
            en: "Recording could not start."
        )
    }
    static var addTitle: String { Localization.text(de: "Hinzufügen", en: "Add") }
    static var deleteTitle: String { Localization.text(de: "Löschen", en: "Delete") }
    static var cancelTitle: String { Localization.text(de: "Abbrechen", en: "Cancel") }
    static var missingModifierHint: String {
        Localization.text(
            de: "Ein Kürzel braucht ⌘ oder ⌃ (bei Buchstaben, Ziffern, Satzzeichen, Leertaste und Tab). Halte eine davon gedrückt.",
            en: "A shortcut needs ⌘ or ⌃ (for letters, digits, punctuation, Space and Tab). Hold one of them."
        )
    }
    static var unsupportedKeyHint: String {
        Localization.text(
            de: "Diese Taste geht nicht. Erlaubt sind Buchstaben, Ziffern, Satzzeichen, Pfeiltasten, Tab, Leertaste, Esc, Bild auf/ab, Pos1 und Ende.",
            en: "This key is not supported. Allowed are letters, digits, punctuation, arrow keys, Tab, Space, Esc, Page Up/Down, Home and End."
        )
    }
    static var emptyNameHint: String {
        Localization.text(
            de: "Gib dem Kürzel einen Namen.",
            en: "Give the shortcut a name."
        )
    }

    static func reservedHint(_ keysText: String) -> String {
        Localization.text(
            de: "\(keysText) ist ein Systemkürzel von macOS. Wähle eine andere Kombination.",
            en: "\(keysText) is a macOS system shortcut. Choose a different combination."
        )
    }

    static func savedHint(title: String, keysText: String) -> String {
        Localization.text(de: "Gespeichert: „\(title)“ auf \(keysText).", en: "Saved: “\(title)” on \(keysText).")
    }

    static func usageText(_ count: Int) -> String? {
        switch count {
        case 0: nil
        case 1: Localization.text(de: "Auf 1 Geste", en: "On 1 gesture")
        default: Localization.text(de: "Auf \(count) Gesten", en: "On \(count) gestures")
        }
    }

    static func rerecordLabel(_ title: String) -> String {
        Localization.text(de: "Tasten von „\(title)“ neu aufnehmen", en: "Record the keys of “\(title)” again")
    }

    static func deletionTitle(_ title: String) -> String {
        Localization.text(de: "Kürzel „\(title)“ löschen?", en: "Delete shortcut “\(title)”?")
    }

    static func deletionMessage(_ pending: PendingDeletion) -> String {
        let single = pending.usageCount == 1
        let place = single
            ? Localization.text(de: "einer Geste", en: "one gesture")
            : Localization.text(de: "\(pending.usageCount) Gesten", en: "\(pending.usageCount) gestures")
        let what = single
            ? Localization.text(de: "wird diese Belegung", en: "this assignment is")
            : Localization.text(de: "werden diese Belegungen", en: "these assignments are")
        return Localization.text(
            de: "„\(pending.title)“ liegt auf \(place). Beim Löschen \(what) entfernt. Standardgesten bekommen wieder ihre Standardaktion.",
            en: "“\(pending.title)” is on \(place). Deleting it removes \(what). Default gestures get their default action back."
        )
    }

    private(set) var recordingTarget: Target?
    var isRecording: Bool { recordingTarget != nil }
    private(set) var hint: Hint?
    private(set) var pendingDeletion: PendingDeletion?
    var draftTitle: String = ""
    private(set) var draftKeys: KeyCombination?

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let bundledBundleIdentifiers: [String]
    @ObservationIgnored private let driver: ShortcutKeyDriver
    @ObservationIgnored private let makeID: () -> String
    @ObservationIgnored private var monitorToken: AnyObject?
    /// Increments on every start and cancel, so events of an earlier recording are ignored.
    @ObservationIgnored private var session = 0

    init(
        settings: SettingsModel,
        bundledBundleIdentifiers: [String],
        driver: ShortcutKeyDriver = .system,
        makeID: @escaping () -> String = { UUID().uuidString }
    ) {
        self.settings = settings
        self.bundledBundleIdentifiers = bundledBundleIdentifiers
        self.driver = driver
        self.makeID = makeID
    }

    var rows: [Row] {
        settings.userShortcuts.map { shortcut in
            let keysText = Self.keysText(shortcut.keys)
            let usage = Self.usageText(settings.userShortcutUsageCount(id: shortcut.id))
            return Row(
                id: shortcut.id,
                title: shortcut.title,
                keysText: keysText,
                usageText: usage,
                accessibilityLabel: [shortcut.title, keysText, usage].compactMap { $0 }.joined(separator: ", ")
            )
        }
    }

    var draftKeysText: String? { draftKeys.map(Self.keysText) }

    var canAddDraft: Bool {
        draftKeys != nil && UserShortcut.normalizedTitle(draftTitle) != nil
    }

    /// Starts recording for `target`, or cancels it when `target` is already recording.
    func toggleRecording(for target: Target) {
        if recordingTarget == target {
            cancelRecording()
            return
        }
        cancelRecording()
        session += 1
        let current = session
        recordingTarget = target
        hint = Hint(target: target, text: Self.recordingPrompt, isError: false)
        monitorToken = driver.install { [weak self] event in
            guard let self else { return false }
            return self.handle(event, session: current)
        }
        if monitorToken == nil {
            recordingTarget = nil
            hint = Hint(target: target, text: Self.recordingUnavailable, isError: true)
        }
    }

    /// Stops recording and removes the key monitor. Idempotent.
    func cancelRecording() {
        session += 1
        stopMonitor()
        if recordingTarget != nil {
            recordingTarget = nil
            hint = nil
        }
    }

    /// Adds the draft as a new shortcut and clears the draft. Refused with a hint for an empty name.
    /// Returns the stored shortcut, so a gesture's action menu can bind it (issue #75).
    @discardableResult
    func addDraft() -> UserShortcut? {
        guard let keys = draftKeys else { return nil }
        guard UserShortcut.normalizedTitle(draftTitle) != nil else {
            hint = Hint(target: .draft, text: Self.emptyNameHint, isError: true)
            return nil
        }
        guard let added = settings.addUserShortcut(title: draftTitle, keys: keys, id: makeID()) else { return nil }
        draftTitle = ""
        draftKeys = nil
        hint = Hint(
            target: .row(added.id),
            text: Self.savedHint(title: added.title, keysText: Self.keysText(added.keys)),
            isError: false
        )
        return added
    }

    /// Renames a shortcut. An empty name keeps the old name and shows a hint.
    func rename(id: String, to title: String) {
        guard let current = settings.userShortcuts.first(where: { $0.id == id }) else { return }
        guard let name = UserShortcut.normalizedTitle(title) else {
            hint = Hint(target: .row(id), text: Self.emptyNameHint, isError: true)
            return
        }
        if name == current.title { return }
        settings.renameUserShortcut(id: id, to: name)
        hint = nil
    }

    /// Deletes an unbound shortcut at once; a bound one waits for `confirmDelete()`.
    func requestDelete(id: String) {
        cancelRecording()
        guard let shortcut = settings.userShortcuts.first(where: { $0.id == id }) else { return }
        let count = settings.userShortcutUsageCount(id: id)
        if count == 0 {
            settings.removeUserShortcut(id: id, bundledBundleIdentifiers: bundledBundleIdentifiers)
            hint = nil
        } else {
            pendingDeletion = PendingDeletion(id: id, title: shortcut.title, usageCount: count)
        }
    }

    /// Deletes the pending shortcut together with every binding that uses it.
    func confirmDelete() {
        guard let pending = pendingDeletion else { return }
        pendingDeletion = nil
        settings.removeUserShortcut(id: pending.id, bundledBundleIdentifiers: bundledBundleIdentifiers)
        hint = nil
    }

    func cancelDelete() {
        pendingDeletion = nil
    }

    private func stopMonitor() {
        if let token = monitorToken {
            driver.remove(token)
        }
        monitorToken = nil
    }

    /// Handles one key press. Always returns `true` while this recording is active, so the key
    /// does not reach Gesto's own menus or windows; `false` for stale or inactive events.
    private func handle(_ event: ShortcutKeyEvent, session: Int) -> Bool {
        guard session == self.session, let target = recordingTarget else { return false }
        switch event {
        case .escape:
            cancelRecording()
        case .key(let character, let modifiers):
            applyRecordingResult(ShortcutRecorder.evaluate(character: character, modifiers: modifiers), target: target)
        case .special(let key, let modifiers):
            applyRecordingResult(ShortcutRecorder.evaluate(special: key, modifiers: modifiers), target: target)
        }
        return true
    }

    /// Shows the hint for a rejected press, or stores the accepted keys for `target`. Shared by
    /// printable keys and special keys (issue #76).
    private func applyRecordingResult(_ result: ShortcutRecordingResult, target: Target) {
        switch result {
        case .rejected(.unsupportedKey):
            hint = Hint(target: target, text: Self.unsupportedKeyHint, isError: true)
        case .rejected(.missingCommandOrControl):
            hint = Hint(target: target, text: Self.missingModifierHint, isError: true)
        case .rejected(.reservedBySystem(let keys)):
            hint = Hint(target: target, text: Self.reservedHint(Self.keysText(keys)), isError: true)
        case .accepted(let keys):
            stopMonitor()
            recordingTarget = nil
            switch target {
            case .draft:
                draftKeys = keys
                hint = nil
            case .row(let id):
                settings.setUserShortcutKeys(keys, forID: id)
                let title = settings.userShortcuts.first { $0.id == id }?.title ?? ""
                hint = Hint(
                    target: target,
                    text: Self.savedHint(title: title, keysText: Self.keysText(keys)),
                    isError: false
                )
            }
        }
    }

    private static func keysText(_ keys: KeyCombination) -> String {
        ActionShortcut(keys: keys)?.displayText ?? keys.key.jsonName.uppercased()
    }
}
