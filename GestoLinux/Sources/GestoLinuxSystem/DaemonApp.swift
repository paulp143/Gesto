#if os(Linux)
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit

/// Composition root of the `gesto` daemon (issues #167–#172): wires the evdev source, the dispatcher,
/// the virtual keyboard and the permission handling, then runs until SIGINT or SIGTERM.
///
/// Unlike the spike it does not exit without rights: it reports the problem and waits, event-driven,
/// until the rights appear. The virtual keyboard exists only while gestures run.
@MainActor
public final class DaemonApp {
    private let options: DaemonOptions
    private let log: @Sendable (String) -> Void = { message in
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
    private var signalSources: [any DispatchSourceSignal] = []
    /// Held open for the whole run; the kernel drops the lock when the process ends.
    private var lockDescriptor: Int32 = -1
    private var keyboard: UInputKeyboard?
    private var reporter: ProblemReporter?
    private var controller: GestureInputController?

    public init(options: DaemonOptions) {
        self.options = options
    }

    /// Never returns: ends with `exit` or when the dead-man timer kills the process.
    public func run() -> Never {
        if options.timeoutSeconds > 0 {
            // SIGALRM's default action ends the process; the kernel then releases every grab and
            // destroys the virtual devices, so a hung daemon can never leave the mouse dead. A process
            // stopped by SIGSTOP (which cannot be ignored) only dies once it is continued; Ctrl+Z is
            // handled below, and `kill -9` from SSH always works.
            _ = alarm(options.timeoutSeconds)
            log("dead-man timer: \(options.timeoutSeconds) s")
        }
        acquireSingleInstanceLock()

        let log = self.log
        let reporter = ProblemReporter { log("problem: \($0.title). \($0.body)") }
        self.reporter = reporter

        let performer = LinuxShortcutActionPerformer(
            send: { [unowned self] stroke in self.keyboard?.send(stroke) ?? false },
            openGestoSettings: { log("the settings window is not available yet") },
            onSendFailure: { reporter.report(.keyboardWriteFailed) },
            log: { log($0) }
        )
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: LinuxActionMap.defaults), performer: performer)
        let source = LinuxGestureInputSource(
            configuration: RecognizerConfiguration(minimumSegmentLength: options.segmentLength),
            grabsDevices: options.grabsDevices,
            reportsProgress: false,
            log: log,
            onStrokeProgress: { _ in },
            onStrokeEnd: { end in
                switch end {
                case .gesture(let gesture):
                    // Gestures and resolutions only; coordinates never reach the log.
                    log("\(gesture) -> \(dispatcher.dispatch(gesture))")
                case .withoutGesture:
                    dispatcher.cancelPendingConfirmation()
                }
            }
        )
        source.onReaderStopped = { reporter.report(.readerStopped) }

        let permission = LinuxInputPermission(
            probe: .system,
            observe: { _ in },
            stopObserving: {},
            showAdvice: { reporter.report(.inputAccessMissing($0)) },
            openSettings: {}
        )
        let controller = GestureInputController(source: source, permission: permission)
        controller.onStatusChange = { [unowned self] status in
            log("status: \(status)")
            if status == .running {
                reporter.resolveInputAccess()
                self.openKeyboard()
            } else {
                self.closeKeyboard()
            }
        }
        self.controller = controller

        log("Release all mouse buttons. Press Ctrl+C to stop.")
        controller.activate()
        installSignalHandlers()
        dispatchMain()
    }

    // MARK: Lifecycle

    /// One daemon per user session: a second start exits quietly.
    private func acquireSingleInstanceLock() {
        guard let path = LinuxPaths.runtimeLockFile(environment: ProcessInfo.processInfo.environment) else {
            log("neither XDG_RUNTIME_DIR nor HOME is an absolute path; cannot run")
            exit(1)
        }
        let directory = (path as NSString).deletingLastPathComponent
        if mkdir(directory, 0o700) != 0, errno != EEXIST {
            log("cannot create \(directory)")
            exit(1)
        }
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            log("cannot open \(path)")
            exit(1)
        }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            log("Gesto is already running.")
            exit(0)
        }
        lockDescriptor = descriptor
    }

    private func openKeyboard() {
        guard keyboard == nil else { return }
        do {
            keyboard = try UInputKeyboard()
            reporter?.resolve(.keyboardUnavailable)
        } catch {
            log("cannot create the virtual keyboard: \(error)")
            reporter?.report(.keyboardUnavailable)
        }
    }

    private func closeKeyboard() {
        keyboard?.close()
        keyboard = nil
    }

    private func installSignalHandlers() {
        // Ctrl+Z (also the undo gesture ↑← in a focused terminal) would freeze the process while the
        // mouse is grabbed. Ignored, the process keeps serving the mouse; so do background reads and writes.
        for number in [SIGTSTP, SIGTTIN, SIGTTOU] { signal(number, SIG_IGN) }

        for number in [SIGINT, SIGTERM] {
            signal(number, SIG_IGN)
            let signalSource = DispatchSource.makeSignalSource(signal: number, queue: .main)
            signalSource.setEventHandler { [weak self] in
                Task { @MainActor in self?.shutdown() }
            }
            signalSource.resume()
            signalSources.append(signalSource)
        }
    }

    private func shutdown() -> Never {
        controller?.deactivate()
        closeKeyboard()
        exit(0)
    }
}
#endif
