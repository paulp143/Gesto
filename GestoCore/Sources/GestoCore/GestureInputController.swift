/// Starts and stops a `GestureInputSource` according to its permission and publishes the status.
///
/// Invariant: `source.start()` is never called while `permission.isGranted` is `false`.
/// Invariant: `source.start()` is never called while `isEnabled` is `false`.
/// All methods are cheap and event-driven; the controller owns no timer.
/// Callbacks may call back into the controller (`isEnabled`, `refresh()`, `deactivate()`); the
/// state is re-read after each callback, so the final state is consistent.
@MainActor
public final class GestureInputController {
    /// Current status. `onStatusChange` fires only when the value actually changes.
    public private(set) var status: GestureInputStatus = .inactive {
        didSet {
            if status != oldValue { onStatusChange?(status) }
        }
    }

    /// Set before `activate()` so the first status is delivered.
    public var onStatusChange: (@MainActor (GestureInputStatus) -> Void)?

    /// Last permission state read by `refresh()`. Starts `false`; `onPermissionChange` fires only
    /// on actual changes. Kept as last known value after `deactivate()`.
    public private(set) var isPermissionGranted = false {
        didSet {
            if isPermissionGranted != oldValue { onPermissionChange?(isPermissionGranted) }
        }
    }

    /// Set before `activate()` so the first granted state is delivered.
    public var onPermissionChange: (@MainActor (Bool) -> Void)?

    /// `false` pauses gestures: the source is stopped (hook removed) and status is `.paused`.
    /// Permission observation continues. Set before `activate()` to start paused.
    public var isEnabled = true {
        didSet {
            if isEnabled != oldValue { refresh() }
        }
    }

    private let source: any GestureInputSource
    private let permission: any GestureInputPermission
    private var isActive = false

    public init(source: any GestureInputSource, permission: any GestureInputPermission) {
        self.source = source
        self.permission = permission
    }

    /// Starts observing the permission, applies the current state and, on the first launch
    /// without permission only, shows the platform prompt. No prompt while paused. Idempotent.
    public func activate() {
        guard !isActive else { return }
        isActive = true
        // Observe before the first check so a change between check and registration is not lost.
        permission.startObserving { [weak self] in
            self?.refresh()
        }
        refresh()
        if status == .permissionMissing, !permission.hasRequestedGrant {
            permission.requestGrant()
        }
    }

    /// Re-reads the permission and reconciles the source. Called on permission-change events
    /// and when the user opens the menu. No-op while inactive.
    public func refresh() {
        guard isActive else { return }
        // One permission read per refresh; published even while paused.
        let granted = permission.isGranted
        isPermissionGranted = granted
        // The callback may have deactivated the controller; nothing may start after that.
        guard isActive else { return }
        guard isEnabled else {
            if source.isRunning { source.stop() }
            status = .paused
            return
        }
        guard granted else {
            if source.isRunning { source.stop() }
            status = .permissionMissing
            return
        }
        if source.isRunning {
            status = .running
            return
        }
        do {
            try source.start()
            status = .running
        } catch {
            status = .unavailable
        }
    }

    /// Stops observation and the source; status becomes `.inactive`. Idempotent.
    public func deactivate() {
        guard isActive else { return }
        isActive = false
        permission.stopObserving()
        if source.isRunning { source.stop() }
        status = .inactive
    }

    /// Opens the platform settings page for the permission.
    public func openPermissionSettings() {
        permission.openSettings()
    }
}
