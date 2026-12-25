import GestoCore
import Observation

/// Records one key combination through the key monitor. Shared by the shortcut settings and the gesture
/// dialog; the key monitor is installed only while a recording runs.
@MainActor
@Observable
final class ShortcutKeyRecorder {
    enum Event: Equatable {
        case accepted(KeyCombination)
        /// The press is not allowed; the recording goes on.
        case rejected(hint: String)
        case cancelled
    }

    private(set) var isRecording = false

    @ObservationIgnored private let driver: ShortcutKeyDriver
    @ObservationIgnored private var monitorToken: AnyObject?
    @ObservationIgnored private var report: (@MainActor (Event) -> Void)?
    /// Increments on every start and stop, so events of an earlier recording are ignored.
    @ObservationIgnored private var session = 0

    init(driver: ShortcutKeyDriver = .system) {
        self.driver = driver
    }

    /// Starts recording and replaces a running one without a report. `false` if the key monitor could not start.
    /// `.accepted` and `.cancelled` end the recording before they are reported.
    func start(_ report: @escaping @MainActor (Event) -> Void) -> Bool {
        stop()
        let current = session
        monitorToken = driver.install { [weak self] event in
            guard let self else { return false }
            return self.handle(event, session: current)
        }
        guard monitorToken != nil else { return false }
        self.report = report
        isRecording = true
        return true
    }

    /// Stops recording and removes the key monitor, without a report. Idempotent.
    func stop() {
        session += 1
        if let token = monitorToken {
            driver.remove(token)
        }
        monitorToken = nil
        report = nil
        if isRecording {
            isRecording = false
        }
    }

    /// Always `true` while this recording is active, so the key does not reach Gesto's own menus or windows;
    /// `false` for stale events.
    private func handle(_ event: ShortcutKeyEvent, session: Int) -> Bool {
        guard session == self.session, let report else { return false }
        let result: ShortcutRecordingResult
        switch event {
        case .escape:
            stop()
            report(.cancelled)
            return true
        case .key(let character, let modifiers):
            result = ShortcutRecorder.evaluate(character: character, modifiers: modifiers)
        case .special(let key, let modifiers):
            result = ShortcutRecorder.evaluate(special: key, modifiers: modifiers)
        }
        switch result {
        case .rejected(.unsupportedKey):
            report(.rejected(hint: UserShortcutsSettingsModel.unsupportedKeyHint))
        case .rejected(.missingCommandOrControl):
            report(.rejected(hint: UserShortcutsSettingsModel.missingModifierHint))
        case .rejected(.reservedBySystem(let keys)):
            report(.rejected(hint: UserShortcutsSettingsModel.reservedHint(UserShortcutsSettingsModel.keysText(keys))))
        case .accepted(let keys):
            stop()
            report(.accepted(keys))
        }
        return true
    }
}
