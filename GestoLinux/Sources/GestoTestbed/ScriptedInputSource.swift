#if os(Linux)
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit
import GestoLinuxSystem

/// Plays strokes from a named pipe instead of reading a mouse: one stroke per line, its directions separated by
/// spaces, such as `down up`.
@MainActor
final class ScriptedInputSource: DaemonInputSource {
    var onReaderStopped: (@MainActor () -> Void)?

    private let path: String?
    private let arguments: DaemonIO.SourceArguments
    private var source: MainQueueReadSource?
    private var pending: [UInt8] = []

    /// Without a path no stroke ever arrives.
    init(path: String?, arguments: DaemonIO.SourceArguments) {
        self.path = path
        self.arguments = arguments
    }

    private(set) var isRunning = false

    func start() throws(GestureInputError) {
        guard !isRunning else { return }
        if let path {
            // For reading and writing: a pipe opened like this never ends when a writer closes it.
            let descriptor = open(path, O_RDWR | O_NONBLOCK | O_CLOEXEC)
            guard descriptor >= 0 else {
                arguments.log("testbed: cannot open the stroke pipe")
                throw .eventHookUnavailable
            }
            source = MainQueueReadSource(
                fileDescriptor: descriptor,
                onReadable: { [weak self] in self?.readStrokes(descriptor) },
                onCancelled: { _ = close(descriptor) }
            )
        }
        isRunning = true
    }

    func stop() {
        source?.cancel()
        source = nil
        pending = []
        isRunning = false
    }

    private var trigger = GestureTrigger.secondaryButtonDrag
    private var keyStroke = ScriptedInputSource.engine(.secondaryButtonDrag)
    /// The extension's probe connection; this source owns it, like the real one.
    private var shellProbe: Int32?

    deinit {
        if let shellProbe { _ = close(shellProbe) }
    }

    func setTrigger(_ trigger: GestureTrigger) {
        self.trigger = trigger
        keyStroke = Self.engine(trigger)
    }

    private static func engine(_ trigger: GestureTrigger) -> KeyStrokeEngine {
        KeyStrokeEngine(tracker: StrokeTracker(trigger: trigger, configuration: RecognizerConfiguration()))
    }

    /// What the extension reports for a key or modifier trigger, without the key code. A press and release without
    /// a stroke ends as under X11, so the daemon asks the extension to play the key.
    func sendKeyInput(_ input: TriggerKeyInput) {
        switch input {
        case .keyDown: arguments.log("testbed: trigger down")
        case .keyUp: arguments.log("testbed: trigger up")
        case .modifiersChanged(let held): arguments.log("testbed: trigger \(held.isEmpty ? "up" : "down")")
        }
        let end = keyStroke.handle(input, timestamp: ProcessInfo.processInfo.systemUptime)
        if let progress = keyStroke.takeProgress() { report(progress) }
        if let end { arguments.onStrokeEnd(end) }
    }

    func setRecognizerConfiguration(_ configuration: RecognizerConfiguration) {}

    func setShellProbe(_ descriptor: Int32?) {
        if let shellProbe { _ = close(shellProbe) }
        shellProbe = descriptor
        arguments.log("testbed: probe \(descriptor == nil ? "gone" : "ready")")
    }

    /// The page in front is blocked (issue #336): a scripted press passes through, as the real reader lets it.
    private var isBlocked = false

    func setGesturesBlocked(_ blocked: Bool) {
        guard blocked != isBlocked else { return }
        isBlocked = blocked
        arguments.log("testbed: gestures blocked \(blocked)")
    }

    func cancelKeyStroke() {
        arguments.log("testbed: trigger cancelled")
        if keyStroke.cancelStroke() { arguments.onStrokeEnd(.withoutGesture) }
    }

    /// Asks the extension at a scripted press, as the reader does, if the trigger needs modifiers.
    private func pressPasses() -> Bool {
        if isBlocked, trigger.button != nil {
            // As the real reader: the daemon asks the agent again.
            arguments.onBlockedPress()
            return true
        }
        guard trigger.button != nil, let wanted = trigger.requiredModifiers else { return false }
        return shellProbe.map { ShellModifierProbe(descriptor: $0).matches(wanted) } != true
    }

    private func readStrokes(_ descriptor: Int32) {
        var buffer = [UInt8](repeating: 0, count: 256)
        while true {
            let count = read(descriptor, &buffer, buffer.count)
            guard count > 0 else { break }
            pending += buffer[0..<count]
        }
        while let end = pending.firstIndex(of: UInt8(ascii: "\n")) {
            let line = String(decoding: pending[..<end], as: UTF8.self)
            pending.removeSubrange(...end)
            play(line)
        }
    }

    private func play(_ line: String) {
        if line == "measure" {
            measureModifierQuestions(1_000)
            return
        }
        if playStep(line) { return }
        let words = line.split(separator: " ")
        let directions = words.compactMap { Direction(rawValue: String($0)) }
        guard !directions.isEmpty, directions.count == words.count else {
            arguments.log("testbed: not a stroke: \(line)")
            return
        }
        let gesture = Gesture(directions)
        if pressPasses() {
            arguments.log("testbed: press passed through")
            return
        }
        report(.pressed)
        report(.directions(gesture))
        arguments.onStrokeEnd(.gesture(gesture))
    }

    /// A stroke in steps, so that a test can move the pointer and look at the screen in between: `begin`,
    /// `show <directions>`, `point` for one trail tick, `end <directions>`. `false` for any other line.
    private func playStep(_ line: String) -> Bool {
        let words = line.split(separator: " ")
        let directions = words.dropFirst().compactMap { Direction(rawValue: String($0)) }
        let areDirections = !directions.isEmpty && directions.count == words.count - 1
        switch words.first {
        case "begin" where words.count == 1:
            report(.pressed)
        case "show" where areDirections:
            report(.directions(Gesture(directions)))
        case "point" where words.count == 1:
            arguments.onTrailTick()
        case "end" where areDirections:
            arguments.onStrokeEnd(.gesture(Gesture(directions)))
        default:
            return false
        }
        return true
    }

    /// How long the extension takes to answer the reader's question at a press, over the real probe.
    private func measureModifierQuestions(_ number: Int) {
        guard let shellProbe else {
            arguments.log("testbed: nothing to measure without a probe")
            return
        }
        let probe = ShellModifierProbe(descriptor: shellProbe)
        var microseconds: [Int] = []
        var unanswered = 0
        for _ in 0..<number {
            let start = DispatchTime.now().uptimeNanoseconds
            if probe.matches([]) == nil { unanswered += 1 }
            microseconds.append(Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000))
        }
        microseconds.sort()
        let p99 = microseconds[(number - 1) * 99 / 100]
        arguments.log("testbed: \(number) questions, p50 \(microseconds[number / 2]) us, p99 \(p99) us, "
            + "max \(microseconds[number - 1]) us, unanswered \(unanswered)")
    }

    /// As the reader: only where the daemon asks for progress.
    private func report(_ progress: StrokeProgress) {
        guard arguments.reportsProgress else { return }
        arguments.onStrokeProgress(progress)
    }
}
#endif
