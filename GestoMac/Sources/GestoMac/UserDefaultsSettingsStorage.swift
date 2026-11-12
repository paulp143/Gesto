import Foundation
import GestoCore

/// `SettingsStorage` backed by UserDefaults: one Data value under `key`.
@MainActor
final class UserDefaultsSettingsStorage: SettingsStorage {
    static let key = "settings"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadSettingsData() -> Data? {
        defaults.data(forKey: Self.key)
    }

    func saveSettingsData(_ data: Data) {
        defaults.set(data, forKey: Self.key)
    }
}
