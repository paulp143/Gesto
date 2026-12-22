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

    func cancelKeyStroke() {
        arguments.log("testbed: trigger cancelled")
        if keyStroke.cancelStroke() { arguments.onStrokeEnd(.withoutGesture) }
    }

    /// Asks the extension at a scripted press, as the reader does, if the trigger needs modifiers.
    private func pressPasses() -> Bool {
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

    /// As the reader: the press where the daemon asks for it, everything else only with something to draw it.
    private func report(_ progress: StrokeProgress) {
        guard arguments.reportsProgress || (progress == .pressed && arguments.reportsPresses) else { return }
        arguments.onStrokeProgress(progress)
    }
}
#endif
