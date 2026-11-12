import Foundation // JSONEncoder/JSONDecoder and Data; available on Linux via swift-corelibs-foundation.

/// User preferences of Gesto as pure data. Persisted by `SettingsStore` through a platform
/// `SettingsStorage`.
///
/// Decoding is field-wise tolerant: a missing, `null` or mistyped field takes its documented
/// default, other fields keep their stored values and unknown keys are ignored. This keeps
/// stored values readable across versions that add or remove fields.
/// Fields are limited to types that always encode (Bool, Int, String, enums), so encoding
/// cannot fail; floating-point fields would need a finite check.
public struct GestoSettings: Codable, Sendable, Equatable {
    /// Documented defaults, used for every missing or invalid field.
    public static let `default` = GestoSettings()

    /// `true`: gestures are recognized (the event hook is installed when permitted).
    /// `false`: paused; the hook is removed. Default: `true`.
    public var gesturesEnabled: Bool

    public init(gesturesEnabled: Bool = true) {
        self.gesturesEnabled = gesturesEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case gesturesEnabled
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = GestoSettings.default
        gesturesEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .gesturesEnabled))
            ?? defaults.gesturesEnabled
    }

    /// Decodes stored data. `nil`, invalid JSON or a non-object top level give `.default`. Never throws.
    public static func decoded(from data: Data?) -> GestoSettings {
        guard let data else { return .default }
        do {
            return try JSONDecoder().decode(GestoSettings.self, from: data)
        } catch {
            return .default
        }
    }

    /// Compact, key-sorted JSON.
    public func encodedData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}
