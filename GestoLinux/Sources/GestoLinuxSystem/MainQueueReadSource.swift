#if os(Linux)
import Dispatch

/// Calls `onReadable` on the main actor whenever `fd` becomes readable (xcb, inotify, agent socket).
///
/// A read source fires again as long as the descriptor stays readable, and the hop to the main actor
/// happens later. So the source is suspended in its handler and resumed only after `onReadable` ran
/// and drained the descriptor: one hop per wake-up, no busy loop, no timer.
@MainActor
final class MainQueueReadSource {
    private var source: (any DispatchSourceRead)?

    init(fileDescriptor: Int32, onReadable: @escaping @MainActor () -> Void) {
        let source = DispatchSource.makeReadSource(fileDescriptor: fileDescriptor, queue: .main)
        source.setEventHandler { [source] in
            source.suspend()
            Task { @MainActor in
                onReadable()
                // Resumed even after `cancel()`: releasing a suspended source would crash.
                source.resume()
            }
        }
        source.resume()
        self.source = source
    }

    /// Stops the callbacks. Idempotent. The descriptor stays open; its owner closes it.
    func cancel() {
        source?.cancel()
        source = nil
    }
}
#endif
