#if os(Linux)
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit

/// Composition root of the spike: wires the evdev source, the dispatcher and the virtual keyboard,
/// then runs until SIGINT or SIGTERM. Gestures resolve through `ActionMap.globalDefaults`.
@MainActor
public final class SpikeApp {
    private let options: SpikeOptions
    private var signalSources: [any DispatchSourceSignal] = []

    public init(options: SpikeOptions) {
        self.options = options
    }

    /// Never returns: ends with `exit` or when the dead-man timer kills the process.
    public func run() -> Never {
        let log: @Sendable (String) -> Void = { message in
            FileHandle.standardError.write(Data((message + "\n").utf8))
        }
        if options.timeoutSeconds > 0 {
            // SIGALRM's default action ends the process; the kernel then releases every grab and
            // destroys the virtual devices, so a hung spike can never leave the mouse dead.
            _ = alarm(options.timeoutSeconds)
            log("dead-man timer: \(options.timeoutSeconds) s")
        }
        log("Release all mouse buttons. Press Ctrl+C to stop.")

        let permission = LinuxInputPermission(probe: .system, printAdvice: { log($0) })
        let keyboard: UInputKeyboard
        do {
            keyboard = try UInputKeyboard()
        } catch {
            log("cannot create the virtual keyboard: \(error)")
            log(LinuxInputPermission.advice)
            exit(1)
        }

        let performer = LinuxShortcutActionPerformer(
            send: { stroke in
                if !keyboard.send(stroke) { log("keyboard write failed; the gesture was lost") }
            },
            log: { log($0) }
        )
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        let source = LinuxGestureInputSource(
            configuration: RecognizerConfiguration(minimumSegmentLength: options.segmentLength),
            grabsDevices: options.grabsDevices,
            log: log,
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
