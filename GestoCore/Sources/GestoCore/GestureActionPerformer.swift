/// Platform seam: executes a `GestureAction` in the frontmost app (macOS: a keyboard shortcut).
@MainActor
public protocol GestureActionPerformer: AnyObject {
    /// Executes `action`. Called synchronously from the input hook, so it must return quickly;
    /// implementations may defer the platform work. Actions the platform cannot perform are
    /// ignored silently. Never throws.
    func perform(_ action: GestureAction)
}
