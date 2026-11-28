#if os(Linux)
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit

/// Composition root of the spike: wires the evdev source, the dispatcher and the virtual keyboard,
/// then runs until SIGINT or SIGTERM. Gestures resolve through `ActionMap.globalDefaults`.
@MainActor
public final class SpikeApp {
    private let options: DaemonOptions
    private var signalSources: [any DispatchSourceSignal] = []

    public init(options: DaemonOptions) {
        self.options = options
    }

    /// Never returns: ends with `exit` or when the dead-man timer kills the process.
    public func run() -> Never {
        let log: @Sendable (String) -> Void = { message in
            FileHandle.standardError.write(Data((message + "\n").utf8))
        }
        if options.timeoutSeconds > 0 {
            // SIGALRM's default action ends the process; the kernel then releases every grab and
            // destroys the virtual devices, so a hung spike can never leave the mouse dead. A process
            // stopped by SIGSTOP (which cannot be ignored) only dies once it is continued; Ctrl+Z is
            // handled below, and `kill -9` from SSH always works.
            _ = alarm(options.timeoutSeconds)
            log("dead-man timer: \(options.timeoutSeconds) s")
        }
        log("Release all mouse buttons. Press Ctrl+C to stop.")

        let permission = LinuxInputPermission(
            probe: .system,
            observe: { _ in },
            stopObserving: {},
            showAdvice: { log($0.explanation) },
            openSettings: {}
        )
        let keyboard: UInputKeyboard
        do {
            keyboard = try UInputKeyboard()
        } catch {
            log("cannot create the virtual keyboard: \(error)")
            log(LinuxAccessState(SystemAccess.facts()).explanation)
            exit(1)
        }

        let performer = LinuxShortcutActionPerformer(
            send: { keyboard.send($0) },
            openGestoSettings: {},
            onSendFailure: { log("keyboard write failed; the gesture was lost") },
            log: { log($0) }
        )
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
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
        let controller = GestureInputController(source: source, permission: permission)
        controller.onStatusChange = { log("status: \($0)") }
        controller.activate()
        guard controller.status == .running else {
            log("not running (status: \(controller.status))")
            exit(1)
        }

        // Ctrl+Z (also the undo gesture ↑← in a focused terminal) would freeze the process while the
        // mouse is grabbed. Ignored, the process keeps serving the mouse; so do background reads and writes.
        for number in [SIGTSTP, SIGTTIN, SIGTTOU] { signal(number, SIG_IGN) }

        for number in [SIGINT, SIGTERM] {
            signal(number, SIG_IGN)
            let signalSource = DispatchSource.makeSignalSource(signal: number, queue: .main)
            signalSource.setEventHandler {
                Task { @MainActor in
                    controller.deactivate()
                    keyboard.close()
                    exit(0)
                }
            }
            signalSource.resume()
            signalSources.append(signalSource)
        }
        dispatchMain()
    }
}
#endif
