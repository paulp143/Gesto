import Foundation

/// Where the usage statistics live on this Mac (issue #215): `<Application Support>/<bundle id>/Statistics`.
/// Debug and Release builds have different bundle identifiers, so their statistics never mix.
enum StatisticsLocation {
    static let folderName = "Statistics"
    /// Release identifier, used when the app has no bundle identifier.
    private static let fallbackBundleIdentifier = "com.gesto.app"

    /// The statistics folder for `bundleIdentifier` below `applicationSupport`, `nil` without Application Support.
    static func directory(bundleIdentifier: String?, applicationSupport: URL?) -> URL? {
        guard let applicationSupport else { return nil }
        return applicationSupport
            .appendingPathComponent(bundleIdentifier ?? fallbackBundleIdentifier, isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
    }

    /// The statistics folder of the running app, `nil` if the system has no Application Support folder.
    static func live() -> URL? {
        directory(
            bundleIdentifier: Bundle.main.bundleIdentifier,
            applicationSupport: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        )
    }
}
