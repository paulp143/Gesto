import Observation

/// Holds a value the user is still changing and writes it once it rests (issue #177). A colour wheel or a
/// slider produces a value for every step; writing each one would rewrite the settings and re-apply every
/// setting dozens of times a second. `flush()` writes at once (end of a drag, pane closing).
///
/// The one-shot timer runs only while the user changes the value, never on the mouse path of a gesture.
@MainActor
@Observable
final class SettlingWriter<Value: Equatable> {
    static var defaultDelay: Duration { .milliseconds(300) }

    /// The value not written yet; views show it instead of the stored one while it is set.
    private(set) var pending: Value?
    @ObservationIgnored private var write: (@MainActor (Value) -> Void)?
    @ObservationIgnored private let delay: Duration
    @ObservationIgnored private let timer: any OneShotTimer

    init(delay: Duration = SettlingWriter.defaultDelay, timer: any OneShotTimer = TaskOneShotTimer()) {
        self.delay = delay
        self.timer = timer
    }

    /// Remembers `value` and writes it with `write` once no newer value arrived for the delay.
    func propose(_ value: Value, write: @escaping @MainActor (Value) -> Void) {
        pending = value
        self.write = write
        timer.schedule(after: delay) { [weak self] in self?.flush() }
    }

    /// Writes a pending value now. Nothing happens without one.
    func flush() {
        timer.cancel()
        guard let value = pending, let write else { return }
        pending = nil
        self.write = nil
        write(value)
    }

    /// Drops a pending value without writing it, for example when another control set the setting.
    func cancel() {
        timer.cancel()
        pending = nil
        write = nil
    }
}
