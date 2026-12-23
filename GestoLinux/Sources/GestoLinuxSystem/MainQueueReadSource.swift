#if os(Linux)
import Dispatch

/// Calls `onReadable` on the main actor whenever `fd` becomes readable (xcb, inotify, agent socket).
///
/// A read source fires again as long as the descriptor stays readable, and the hop to the main actor
/// happens later. So the source is suspended in its handler and resumed only after `onReadable` ran
/// and drained the descriptor: one hop per wake-up, no busy loop, no timer.
///
/// `cancel()` takes effect asynchronously, and the descriptor must stay open until it did: closing it
/// earlier breaks libdispatch's bookkeeping, and a reused descriptor number could then attach the next
/// source to the dead registration. So the owner closes the descriptor in `onCancelled`.
@MainActor
package final class MainQueueReadSource {
    private var source: (any DispatchSourceRead)?

    /// `onCancelled` runs on the main actor once the source is fully cancelled and will not touch
    /// `fileDescriptor` again: the place to close it.
    package init(
        fileDescriptor: Int32,
        onReadable: @escaping @MainActor () -> Void,
        onCancelled: @escaping @MainActor () -> Void
    ) {
        let source = DispatchSource.makeReadSource(fileDescriptor: fileDescriptor, queue: .main)
        source.setCancelHandler {
            Task { @MainActor in onCancelled() }
        }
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

    /// Stops the callbacks. Idempotent. The descriptor stays open until `onCancelled` ran.
    package func cancel() {
        source?.cancel()
        source = nil
    }
}
#endif
