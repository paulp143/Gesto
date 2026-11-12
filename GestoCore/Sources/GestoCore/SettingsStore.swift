/// Loads settings once, applies changes immediately and persists them.
/// Reads from `settings` are plain property reads; nothing here touches the event-tap hot path.
@MainActor
public final class SettingsStore {
    /// Current settings. Defaults if storage was empty or invalid.
    public private(set) var settings: GestoSettings
    /// Fires after every effective change, after the value was saved. Not on load.
    public var onChange: (@MainActor (GestoSettings) -> Void)?

    private let storage: any SettingsStorage

    /// Reads storage once. Invalid data is not overwritten until the first change.
    public init(storage: any SettingsStorage) {
        self.storage = storage
        self.settings = GestoSettings.decoded(from: storage.loadSettingsData())
    }

    /// Applies `change`. No-op (no write, no callback) if the value did not change.
    public func update(_ change: (inout GestoSettings) -> Void) {
        var next = settings
        change(&next)
        guard next != settings else { return }
        settings = next
        // Cannot fail for the field types allowed in `GestoSettings`; if it ever did, the new
        // value still applies for this session and the stored value stays as it was.
        if let data = try? next.encodedData() {
            storage.saveSettingsData(data)
        }
        onChange?(next)
    }
}
