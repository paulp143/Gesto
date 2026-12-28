import GestoCore
import Observation

/// One trigger row of the General tab (issues #260, #281, #377): the choice of a preset, the entry for a custom
/// trigger and the recorder that captures it. Saving goes through the settings model, so the app delegate applies it.
@MainActor
@Observable
final class GestureTriggerSettingsModel {
    /// The trigger a row edits.
    enum Slot {
        case first, second
    }

    /// What the menu shows: off (second trigger only), one preset, or the custom entry.
    enum Choice: Hashable {
        case off
        case preset(GestureTrigger)
        case custom
    }

    /// Shown under the recorder while it waits for the user's press.
    static var recordingPrompt: String {
        Localization.text(
            de: "Drücke jetzt eine Maustaste, eine Taste oder halte Zusatztasten und lass sie los. Escape bricht ab.",
            en: "Now press a mouse button or a key, or hold modifier keys and release them. Escape cancels."
        )
    }

    /// Shown after recording the trigger of the other row.
    static var duplicateHint: String {
        Localization.text(de: "Wird schon als Auslöser verwendet", en: "Already used as a trigger")
    }

    static func title(for choice: Choice) -> String {
        switch choice {
        case .off: Localization.text(de: "Aus", en: "Off")
        case .preset(let preset): preset.displayName
        case .custom: GestureTrigger.customChoiceTitle
        }
    }

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let driver: TriggerRecorderDriver
    @ObservationIgnored private let slot: Slot
    @ObservationIgnored private var recorder = TriggerRecorder()
    @ObservationIgnored private var monitor: AnyObject?
    /// Called when a recording starts, so the other row ends its recording and drops its hint.
    @ObservationIgnored var onRecordingStart: (@MainActor () -> Void)?

    /// `true` while the recorder waits for a press.
    private(set) var isRecording = false
    /// Text under the recorder: the prompt while recording, a rejection after a refused press.
    private(set) var hint: String?

    init(settings: SettingsModel, driver: TriggerRecorderDriver = .system, slot: Slot = .first) {
        self.settings = settings
        self.driver = driver
        self.slot = slot
    }

    /// The trigger of this row; `nil` while the second trigger is off.
    var trigger: GestureTrigger? {
        switch slot {
        case .first: settings.gestureTrigger
        case .second: settings.secondGestureTrigger
        }
    }

    /// The entries of the menu, in order.
    var options: [Choice] {
        let presets = GestureTrigger.macPresets.map(Choice.preset)
        return (slot == .second ? [.off] : []) + presets + [.custom]
    }

    /// The menu's selection. Choosing a preset or "off" saves it and ends a recording; choosing the custom entry
    /// starts one. An unavailable choice is ignored.
    var choice: Choice {
        get {
            if isRecording { return .custom }
            guard let trigger else { return .off }
            return GestureTrigger.macPresets.contains(trigger) ? .preset(trigger) : .custom
        }
        set {
            guard !isUnavailable(newValue) else { return }
            switch newValue {
            case .off:
                finish(hint: nil)
                save(nil)
            case .preset(let preset):
                finish(hint: nil)
                save(preset)
            case .custom:
                startRecording()
            }
        }
    }

    /// `true` for the preset the other row uses, and for "off" in the first row.
    func isUnavailable(_ choice: Choice) -> Bool {
        switch choice {
        case .off: slot == .first
        case .preset(let preset): isUsedByOtherRow(preset)
        case .custom: false
        }
    }

    /// Warnings for the trigger in use. They never block a trigger.
    var warnings: [String] {
        guard let trigger else { return [] }
        return TriggerConflicts.conflicts(for: trigger, on: .macOS, isTypingKey: TriggerKeyLabel.isTypingKey)
            .map(\.macMessage)
            .filter { !$0.isEmpty }
    }

    /// Warning if both triggers get in each other's way. Only the second row has it, so it shows once.
    var overlapWarning: String? {
        guard slot == .second else { return nil }
        return TriggerConflicts.overlap(settings.settings.gestureTriggers)?.macMessage
    }

    func startRecording() {
        guard !isRecording else { return }
        onRecordingStart?()
        recorder = TriggerRecorder()
        monitor = driver.install { [weak self] input in
            self?.handle(input) ?? false
        }
        isRecording = true
        hint = Self.recordingPrompt
    }

    func cancelRecording() {
        guard isRecording else { return }
        finish(hint: nil)
    }

    /// The user left the page: ends a recording and removes an old refusal.
    func endInteraction() {
        finish(hint: nil)
    }

    /// Feeds one press to the recorder. Returns `true` to swallow it.
    private func handle(_ input: TriggerRecorder.Input) -> Bool {
        switch recorder.handle(input) {
        case .recording:
            return true
        case .recorded(let recorded):
            if isUsedByOtherRow(recorded) {
                finish(hint: Self.duplicateHint)
            } else {
                save(recorded)
                finish(hint: nil)
            }
            return true
        case .rejected(let rejection):
            // The press is passed on, so the recorder's "Abbrechen" button still works.
            finish(hint: rejection.message)
            return false
        case .cancelled:
            finish(hint: nil)
            return true
        }
    }

    private func isUsedByOtherRow(_ candidate: GestureTrigger) -> Bool {
        let other = slot == .first ? settings.secondGestureTrigger : settings.gestureTrigger
        return other?.hasSameInput(as: candidate) ?? false
    }

    /// The first trigger is never off; `choice` refuses that before.
    private func save(_ trigger: GestureTrigger?) {
        switch slot {
        case .first:
            if let trigger { settings.gestureTrigger = trigger }
        case .second:
            settings.secondGestureTrigger = trigger
        }
    }

    private func finish(hint: String?) {
        if let monitor {
            driver.remove(monitor)
        }
        monitor = nil
        isRecording = false
        self.hint = hint
    }
}

/// Both trigger rows (issue #377). Only one of them records at a time.
@MainActor
struct GestureTriggerRows {
    let first: GestureTriggerSettingsModel
    let second: GestureTriggerSettingsModel

    init(settings: SettingsModel, driver: TriggerRecorderDriver = .system) {
        let first = GestureTriggerSettingsModel(settings: settings, driver: driver, slot: .first)
        let second = GestureTriggerSettingsModel(settings: settings, driver: driver, slot: .second)
        first.onRecordingStart = { [weak second] in second?.endInteraction() }
        second.onRecordingStart = { [weak first] in first?.endInteraction() }
        self.first = first
        self.second = second
    }
}
