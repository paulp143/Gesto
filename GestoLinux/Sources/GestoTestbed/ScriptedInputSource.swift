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

    func setTrigger(_ trigger: GestureTrigger) {}
    func sendKeyInput(_ input: TriggerKeyInput) {}
    func setRecognizerConfiguration(_ configuration: RecognizerConfiguration) {}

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
        arguments.onStrokeProgress(.pressed)
        arguments.onStrokeProgress(.directions(gesture))
        arguments.onStrokeEnd(.gesture(gesture))
    }
}
#endif
