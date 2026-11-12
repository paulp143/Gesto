import Foundation
import GestoCore

/// In-memory `SettingsStorage` for Mac tests.
@MainActor
final class InMemorySettingsStorage: SettingsStorage {
    var data: Data?

    init(data: Data? = nil) {
        self.data = data
    }

    func loadSettingsData() -> Data? {
        data
    }

    func saveSettingsData(_ data: Data) {
        self.data = data
    }
}

/// Error thrown by test doubles.
struct TestError: Error {}

/// Runs `body` with a fresh, isolated UserDefaults suite and removes it afterwards.
@MainActor
func withTestDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
    let suiteName = "GestoTests.\(UUID().uuidString)"
    guard let defaults = UserDefaults(suiteName: suiteName) else {
        preconditionFailure("Could not create UserDefaults suite \(suiteName)")
    }
    defer { defaults.removePersistentDomain(forName: suiteName) }
    try body(defaults)
}
