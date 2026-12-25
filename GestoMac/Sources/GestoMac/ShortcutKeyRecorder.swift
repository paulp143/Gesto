import AppKit
import GestoCore
import Observation

/// Records one key combination through the key monitor. Shared by the shortcut settings and the gesture
/// dialog; the key monitor is installed only while a recording runs. A recording also ends, as cancelled,
/// when Gesto stops being the active app.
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
    @ObservationIgnored private let notificationCenter: NotificationCenter
    /// Watches for Gesto resigning active, only while a recording runs.
    @ObservationIgnored private var resignObserver: (any NSObjectProtocol)?

    init(driver: ShortcutKeyDriver = .system, notificationCenter: NotificationCenter = .default) {
        self.driver = driver
        self.notificationCenter = notificationCenter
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
        // AppKit posts this on the main thread, and without a queue the block runs right there.
        resignObserver = notificationCenter.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.cancel(session: current) }
        }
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
        if let observer = resignObserver {
            notificationCenter.removeObserver(observer)
        }
        resignObserver = nil
        report = nil
        if isRecording {
            isRecording = false
        }
    }

    private func cancel(session: Int) {
        guard session == self.session, let report else { return }
        stop()
        report(.cancelled)
    }

    /// Always `true` while this recording is active, so the key does not reach Gesto's own menus or windows;
    /// `false` for stale events.
    private func handle(_ event: ShortcutKeyEvent, session: Int) -> Bool {
        guard session == self.session, let report else { return false }
        let result: ShortcutRecordingResult
        switch event {
        case .escape:
            cancel(session: session)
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
