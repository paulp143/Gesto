#if os(Linux)
import Foundation
import Glibc
import GestoAgentProtocol
import GestoCore
import GestoLinuxKit

/// Where the shortcuts go. `UInputKeyboard` is the real one.
@MainActor
package protocol KeyStrokeSink: AnyObject {
    /// `false` if the stroke could not be sent.
    @discardableResult
    func send(_ stroke: LinuxKeyStroke) -> Bool
    func close()
}

/// Where the strokes come from, with what the daemon changes while it runs. `LinuxGestureInputSource` is the real one.
@MainActor
package protocol DaemonInputSource: GestureInputSource {
    var onReaderStopped: (@MainActor () -> Void)? { get set }
    func setTrigger(_ trigger: GestureTrigger)
    func sendKeyInput(_ input: TriggerKeyInput)
    func setRecognizerConfiguration(_ configuration: RecognizerConfiguration)
    /// Takes ownership of the descriptor; `nil` means there is none.
    func setShellProbe(_ descriptor: Int32?)
    func cancelKeyStroke()
    /// The page in front is blocked (issue #336): a press of the trigger button passes through. Kept for every reader
    /// that starts, and looked at only at a press.
    func setGesturesBlocked(_ blocked: Bool)
}

/// The GTK agent as the daemon sees it. `AgentConnection` is the real one.
@MainActor
package protocol AgentLink: AnyObject {
    /// Called at every end of the agent that nobody asked for.
    var onEnded: (@MainActor () -> Void)? { get set }
    func start() -> Bool
    /// `false` if the whole message did not go to the agent.
    @discardableResult
    func send(_ message: DaemonToAgent) -> Bool
    func stop()
}

extension AgentConnection: AgentLink {}

/// Reports that the access to the input devices may have changed.
@MainActor
package protocol AccessObserving: AnyObject {
    func observe(_ onChange: @escaping @MainActor () -> Void)
    func stop()
}

extension UInputKeyboard: KeyStrokeSink {}
extension LinuxGestureInputSource: DaemonInputSource {}
extension LinuxPermissionObserver: AccessObserving {}

/// What the daemon needs from the machine. `.system` is evdev and uinput; `withoutDevices` is for the test program,
/// which runs the same daemon without touching any input device.
@MainActor
package struct DaemonIO {
    /// The arguments of `LinuxGestureInputSource.init`.
    package struct SourceArguments {
        package let configuration: RecognizerConfiguration
        package let grabsDevices: Bool
        package let reportsProgress: Bool
        package let modifierProbeKind: ModifierProbeKind
        package let log: @Sendable (String) -> Void
        package let onStrokeProgress: @MainActor @Sendable (StrokeProgress) -> Void
        package let onStrokeEnd: @MainActor @Sendable (StrokeEnd) -> Void
        package let onTrailTick: @MainActor @Sendable () -> Void
        /// A press of the trigger button passed through because the page in front is blocked (issue #336).
        package let onBlockedPress: @MainActor @Sendable () -> Void
    }

    /// The arguments of `AgentConnection.init`.
    package struct AgentArguments {
        package let executablePath: String
        package let enablesHUD: Bool
        package let log: @Sendable (String) -> Void
        package let onMessage: @MainActor (AgentToDaemon) -> Void
    }

    typealias DesktopFactory = @MainActor (
        _ session: LinuxSession,
        _ log: @escaping @Sendable (String) -> Void,
        _ dumpsWMClass: Bool,
        _ environment: [String: String],
        _ hasProfile: @escaping @MainActor (String) -> Bool
    ) -> any DesktopBackend

    package var makeSource: @MainActor (SourceArguments) -> any DaemonInputSource
    package var makeKeyboard: @MainActor () throws -> any KeyStrokeSink
    package var permission: LinuxInputPermission.Probe
    package var makeAccessObserver: @MainActor (@escaping @Sendable (String) -> Void) -> any AccessObserving
    /// The agent; tests replace it to see what the agent is told and to answer for it.
    package var makeAgent: @MainActor (AgentArguments) -> any AgentLink = {
        AgentConnection(executablePath: $0.executablePath, enablesHUD: $0.enablesHUD, log: $0.log, onMessage: $0.onMessage)
    }
    /// The timers of the daemon's own delays; tests fire them by hand.
    package var makeTimer: @MainActor () -> any LinuxOneShotTimer = { TaskOneShotTimer() }
    /// The same for every program; tests replace it to see what the desktop is told.
    var makeDesktop: DesktopFactory = {
        DaemonApp.makeDesktop(for: $0, log: $1, dumpsWMClass: $2, environment: $3, hasProfile: $4)
    }

    package static var system: DaemonIO {
        DaemonIO(
            makeSource: {
                LinuxGestureInputSource(
                    configuration: $0.configuration,
                    grabsDevices: $0.grabsDevices,
                    reportsProgress: $0.reportsProgress,
                    modifierProbeKind: $0.modifierProbeKind,
                    log: $0.log,
                    onStrokeProgress: $0.onStrokeProgress,
                    onStrokeEnd: $0.onStrokeEnd,
                    onTrailTick: $0.onTrailTick,
                    onBlockedPress: $0.onBlockedPress
                )
            },
            makeKeyboard: { try UInputKeyboard() },
            permission: .system,
            makeAccessObserver: { LinuxPermissionObserver(log: $0) }
        )
    }

    /// Access counts as granted and nothing is watched, so no device file is ever looked at.
    package static func withoutDevices(
        makeSource: @escaping @MainActor (SourceArguments) -> any DaemonInputSource,
        makeKeyboard: @escaping @MainActor () -> any KeyStrokeSink
    ) -> DaemonIO {
        DaemonIO(
            makeSource: makeSource,
            makeKeyboard: makeKeyboard,
            permission: LinuxInputPermission.Probe(facts: {
                LinuxAccessFacts(uinputExists: true, uinputWritable: true, ruleInstalled: true, anyEventNodeReadable: true)
            }),
            makeAccessObserver: { _ in NoAccessObserver() }
        )
    }

    /// Whether the test program may run with this `XDG_RUNTIME_DIR`: an existing folder that is not the one of a
    /// real login session (`/run/user/`), also not through a link. So it can never serve the user's session.
    package static func isTestRuntimeDirectory(_ path: String?) -> Bool {
        guard let path, path.hasPrefix("/"), let resolved = realpath(path, nil) else { return false }
        defer { free(resolved) }
        return !isBelowLoginRuntime(path) && !isBelowLoginRuntime(String(cString: resolved))
    }

    static func isBelowLoginRuntime(_ path: String) -> Bool {
        let parts = URL(fileURLWithPath: path).standardized.pathComponents
        return parts.starts(with: ["/", "run", "user"])
    }
}

private final class NoAccessObserver: AccessObserving {
    func observe(_ onChange: @escaping @MainActor () -> Void) {}
    func stop() {}
}
#endif
