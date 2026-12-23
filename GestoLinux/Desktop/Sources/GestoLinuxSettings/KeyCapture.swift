#if os(Linux)
import CGestoGtk

/// The window's keys and buttons while they are recorded (issues #282, #345): the trigger section and the gesture
/// dialog share it. `onInput` gets the kind (0 button, 1 key, 2 modifier change), the button or keycode, Gesto's
/// modifier bits and the key's name.
///
/// `stop` releases the callback's context, so it must never run inside `onInput` itself: use `afterCurrentEvent`.
final class KeyCapture {
    private final class Box {
        let action: (Int, UInt32, UInt32, String) -> Void
        /// The capture, so that its token is forgotten when C releases the context (the window closed).
        weak var capture: KeyCapture?
        init(_ action: @escaping (Int, UInt32, UInt32, String) -> Void) { self.action = action }
    }

    private var token: UnsafeMutableRawPointer?

    init(surface: Widget, onInput: @escaping (Int, UInt32, UInt32, String) -> Void) {
        let box = Box(onInput)
        box.capture = self
        let context = Unmanaged.passRetained(box).toOpaque()
        token = gesto_trigger_capture_start(surface, { context, kind, code, modifiers, label in
            guard let context else { return }
            let box = Unmanaged<Box>.fromOpaque(context).takeUnretainedValue()
            box.action(Int(kind), code, modifiers, label.map { String(cString: $0) } ?? "")
        }, context, { context in
            guard let context else { return }
            let box = Unmanaged<Box>.fromOpaque(context)
            box.takeUnretainedValue().capture?.token = nil
            box.release()
        })
    }

    /// Ends the recording and releases its context. A second call does nothing.
    func stop() {
        guard let token else { return }
        self.token = nil
        gesto_trigger_capture_stop(token)
    }
}
#endif
