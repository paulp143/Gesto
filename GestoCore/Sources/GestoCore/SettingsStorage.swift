import Foundation // Data only; available on Linux via swift-corelibs-foundation.

/// Platform seam: persists the encoded settings as one opaque value (macOS: UserDefaults).
@MainActor
public protocol SettingsStorage: AnyObject {
    /// Stored bytes, or `nil` if nothing (or a value of another type) is stored.
    func loadSettingsData() -> Data?
    /// Replaces the stored bytes.
    func saveSettingsData(_ data: Data)
}
