import AppKit
import Carbon.HIToolbox
import GestoCore

/// Installs the local monitor that feeds the trigger recorder (issue #281). A seam so the recorder model is
/// testable without AppKit events. The token returned by `install` is opaque to the caller.
struct TriggerRecorderDriver {
    /// Installs a monitor for mouse downs, keys and modifier changes; the handler returns `true` to swallow the event.
    let install: @MainActor (_ handler: @escaping @MainActor (TriggerRecorder.Input) -> Bool) -> AnyObject?
    let remove: @MainActor (_ token: AnyObject) -> Void

    /// Local `NSEvent` monitor for Gesto's own windows only, never a global monitor. Key repeats are swallowed
    /// without reaching the recorder.
    static let system = TriggerRecorderDriver(
        install: { handler in
            guard let monitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .flagsChanged],
                handler: { event in
                    let swallow = MainActor.assumeIsolated { () -> Bool in
                        guard let input = TriggerRecorderMonitor.input(
                            type: event.type,
                            buttonNumber: event.buttonNumber,
                            keyCode: event.keyCode,
                            modifierFlags: event.modifierFlags,
                            character: event.charactersIgnoringModifiers?.first,
                            isRepeat: event.isARepeat
                        ) else {
                            return event.type == .keyDown
                        }
                        return handler(input)
                    }
                    return swallow ? nil : event
                }
            ) else { return nil }
            return SystemRecorderMonitor(monitor: monitor)
        },
        remove: { token in
            guard let recorder = token as? SystemRecorderMonitor else { return }
            NSEvent.removeMonitor(recorder.monitor)
        }
    )
}

@MainActor
private final class SystemRecorderMonitor {
    let monitor: Any

    init(monitor: Any) {
        self.monitor = monitor
    }
}

/// Maps AppKit events to recorder inputs (issue #281).
enum TriggerRecorderMonitor {
    /// The recorder input of one event, or `nil` for events the recorder does not use. Key repeats are `nil`.
    static func input(
        type: NSEvent.EventType,
        buttonNumber: Int,
        keyCode: UInt16,
        modifierFlags: NSEvent.ModifierFlags,
        character: Character?,
        isRepeat: Bool
    ) -> TriggerRecorder.Input? {
        let modifiers = modifiers(modifierFlags)
        switch type {
        case .leftMouseDown:
            return .pointerDown(.primary, modifiers: modifiers)
        case .rightMouseDown:
            return .pointerDown(.secondary, modifiers: modifiers)
        case .otherMouseDown:
            guard let button = PointerButton(number: buttonNumber) else { return nil }
            return .pointerDown(button, modifiers: modifiers)
        case .keyDown:
            guard !isRepeat else { return nil }
            let key = TriggerKey(code: keyCode, label: TriggerKeyLabel.label(keyCode: keyCode, character: character))
            return .keyDown(key, modifiers: modifiers, isCancelKey: Int(keyCode) == kVK_Escape)
        case .flagsChanged:
            return .modifiersChanged(modifiers)
        default:
            return nil
        }
    }

    /// The four modifiers Gesto knows; Caps Lock, Fn and the other flags are ignored.
    static func modifiers(_ flags: NSEvent.ModifierFlags) -> PointerModifiers {
        var result: PointerModifiers = []
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.shift) { result.insert(.shift) }
        if flags.contains(.command) { result.insert(.command) }
        return result
    }
}
