import GestoCore
import Observation

/// The trigger section of the General tab (issues #260, #281): the preset picker, the entry for a custom trigger
/// and the recorder that captures it. Saving goes through the settings model, so the app delegate applies it.
@MainActor
@Observable
final class GestureTriggerSettingsModel {
    /// What the picker shows: one preset, or the custom entry.
    enum Choice: Hashable {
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

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let driver: TriggerRecorderDriver
    @ObservationIgnored private var recorder = TriggerRecorder()
    @ObservationIgnored private var monitor: AnyObject?

    /// `true` while the recorder waits for a press.
    private(set) var isRecording = false
    /// Text under the recorder: the prompt while recording, a rejection after a refused press.
    private(set) var hint: String?

    init(settings: SettingsModel, driver: TriggerRecorderDriver = .system) {
        self.settings = settings
        self.driver = driver
    }

    /// The trigger in use.
    var trigger: GestureTrigger { settings.gestureTrigger }

    /// The picker's selection. Choosing a preset saves it and ends a recording; choosing the custom entry starts one.
    var choice: Choice {
        get {
            if isRecording { return .custom }
            return GestureTrigger.macPresets.contains(trigger) ? .preset(trigger) : .custom
        }
        set {
            switch newValue {
            case .preset(let preset):
                cancelRecording()
                settings.gestureTrigger = preset
            case .custom:
                startRecording()
            }
        }
    }

    /// Warnings for the trigger in use. They never block a trigger.
    var warnings: [String] {
        TriggerConflicts.conflicts(for: trigger, on: .macOS, isTypingKey: TriggerKeyLabel.isTypingKey)
            .map(\.macMessage)
            .filter { !$0.isEmpty }
    }

    func startRecording() {
        guard !isRecording else { return }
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

    /// Feeds one press to the recorder. Returns `true` to swallow it.
    private func handle(_ input: TriggerRecorder.Input) -> Bool {
        switch recorder.handle(input) {
        case .recording:
            return true
        case .recorded(let recorded):
            settings.gestureTrigger = recorded
            finish(hint: nil)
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

    private func finish(hint: String?) {
        if let monitor {
            driver.remove(monitor)
        }
        monitor = nil
        isRecording = false
        self.hint = hint
    }
}
