import CoreGraphics
import Foundation
import GestoCore
import os

/// Creates and removes the help bar tap. A seam so the lifecycle is testable without a real tap.
/// The token returned by `install` is opaque to the caller.
struct MouseDownTapDriver {
    let install: @MainActor (_ mask: CGEventMask, _ userInfo: UnsafeMutableRawPointer) -> AnyObject?
    let remove: @MainActor (AnyObject) -> Void
    /// Session tap, head insert, `.defaultTap` (Accessibility suffices; `.listenOnly` would need
    /// Input Monitoring), mask from `CGEventBridge.helpBarDismissEventMask(for:)`, main run loop, common modes.
    static let system = MouseDownTapDriver(
        install: { mask, userInfo in
            guard let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: mouseDownMonitorCallback,
                userInfo: userInfo
            ) else { return nil }
            guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
                CFMachPortInvalidate(port)
                return nil
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            return SystemMouseDownTap(port: port, source: source)
        },
        remove: { token in
            guard let tap = token as? SystemMouseDownTap else { return }
            CGEvent.tapEnable(tap: tap.port, enable: false)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), tap.source, .commonModes)
            CFMachPortInvalidate(tap.port)
        }
    )
}

@MainActor
private final class SystemMouseDownTap {
    let port: CFMachPort
    let source: CFRunLoopSource

    init(port: CFMachPort, source: CFRunLoopSource) {
        self.port = port
        self.source = source
    }
}

private func mouseDownMonitorCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<SystemMouseDownMonitor>.fromOpaque(refcon).takeUnretainedValue()
    MainActor.assumeIsolated {
        monitor.process(type: type)
    }
    return Unmanaged.passUnretained(event)
}

/// `MouseDownMonitor` on a session event tap that exists only while started (issue #28).
@MainActor
final class SystemMouseDownMonitor: MouseDownMonitor {
    private static let logger = Logger(subsystem: "com.gesto.app", category: "helpBar")

    private let driver: MouseDownTapDriver
    /// Decide the mask of the tap: the right button is watched unless it is a trigger (issues #279, #376).
    private var triggers: GestureTriggers
    private var tap: AnyObject?
    private var handler: (@MainActor () -> Void)?
    private var retainedSelf: Unmanaged<SystemMouseDownMonitor>?
    private var isInCallback = false

    init(triggers: GestureTriggers = GestureTriggers(.secondaryButtonDrag), driver: MouseDownTapDriver = .system) {
        self.triggers = triggers
        self.driver = driver
    }

    /// Changes the triggers the mask follows (issue #279). An installed tap is reinstalled with the new mask and the
    /// same handler. During a callback the new mask applies at the next start.
    func setTriggers(_ newTriggers: GestureTriggers) {
        guard newTriggers != triggers else { return }
        guard let current = handler, tap != nil, !isInCallback else {
            triggers = newTriggers
            return
        }
        removeTap()
        triggers = newTriggers
        _ = start(current)
    }

    /// `true` while a tap is installed (also during a deferred removal).
    var isInstalled: Bool { tap != nil }

    func start(_ onMouseDown: @escaping @MainActor () -> Void) -> Bool {
        handler = onMouseDown
        if tap != nil { return true }
        let retained = Unmanaged.passRetained(self)
        guard let newTap = driver.install(CGEventBridge.helpBarDismissEventMask(for: triggers), retained.toOpaque()) else {
            retained.release()
            handler = nil
            Self.logger.error("Help bar event tap could not be created")
            return false
        }
        tap = newTap
        retainedSelf = retained
        return true
    }

    func stop() {
        handler = nil
        if isInCallback {
            Task { [weak self] in
                self?.removeIfStopped()
            }
        } else {
            removeTap()
        }
    }

    private func removeIfStopped() {
        if handler == nil {
            removeTap()
        }
    }

    private func removeTap() {
        guard let tap else { return }
        self.tap = nil
        driver.remove(tap)
        retainedSelf?.release()
        retainedSelf = nil
    }

    /// Body of the C callback. Calls the handler for left/other down and for
    /// `tapDisabledByTimeout`/`tapDisabledByUserInput`; ignores everything else. Never swallows.
    func process(type: CGEventType) {
        switch type {
        case .leftMouseDown, .otherMouseDown, .tapDisabledByTimeout, .tapDisabledByUserInput:
            isInCallback = true
            defer { isInCallback = false }
            handler?()
        default:
            break
        }
    }
}
