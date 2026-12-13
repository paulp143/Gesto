import CoreGraphics
import Foundation
import os

/// Creates and removes the stroke tap of a key or modifier trigger (issue #281). The stroke tap listens to
/// pointer moves and button downs while the trigger is held. A seam so its lifecycle is testable without a
/// real event tap. The token returned by `install` is opaque to the caller.
struct StrokeTapDriver {
    /// Creates the tap for `mask`, disabled; `userInfo` goes to its callback. `nil` if it could not be created.
    let install: @MainActor (_ mask: CGEventMask, _ userInfo: UnsafeMutableRawPointer) -> AnyObject?
    let setEnabled: @MainActor (_ token: AnyObject, _ enabled: Bool) -> Void
    let remove: @MainActor (_ token: AnyObject) -> Void

    /// The real tap: a session tap for the mask, created disabled and enabled only while a key stroke runs.
    /// It never swallows an event (the callback always passes it on). `.defaultTap` keeps the Accessibility
    /// permission as the only one, like the main tap.
    static let system = StrokeTapDriver(
        install: { mask, userInfo in
            guard let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: strokeEventTapCallback,
                userInfo: userInfo
            ) else { return nil }
            guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
                CFMachPortInvalidate(port)
                return nil
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: port, enable: false)
            return SystemStrokeTap(port: port, source: source)
        },
        setEnabled: { token, enabled in
            guard let tap = token as? SystemStrokeTap else { return }
            CGEvent.tapEnable(tap: tap.port, enable: enabled)
        },
        remove: { token in
            guard let tap = token as? SystemStrokeTap else { return }
            CGEvent.tapEnable(tap: tap.port, enable: false)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), tap.source, .commonModes)
            CFMachPortInvalidate(tap.port)
        }
    )
}

@MainActor
private final class SystemStrokeTap {
    let port: CFMachPort
    let source: CFRunLoopSource

    init(port: CFMachPort, source: CFRunLoopSource) {
        self.port = port
        self.source = source
    }
}

/// C callback of the stroke tap. Runs on the main thread, like the main tap's callback. Passes every event on.
private func strokeEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<MacGestureEventTap>.fromOpaque(refcon).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        let timedOut = type == .tapDisabledByTimeout
        MainActor.assumeIsolated { tap.recoverFromDisabledStrokeTap(timedOut: timedOut) }
        return Unmanaged.passUnretained(event)
    }
    if CGEventBridge.isSynthetic(event) {
        return Unmanaged.passUnretained(event)
    }
    let location = event.location
    let timestamp = event.timestamp
    MainActor.assumeIsolated { tap.processStrokeTapEvent(type: type, location: location, timestamp: timestamp) }
    return Unmanaged.passUnretained(event)
}
