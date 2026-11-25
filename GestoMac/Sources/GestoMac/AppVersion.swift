import Foundation

/// Version of the running app as the user sees it (issue #128). Release builds get both values
/// from the git tag (scripts/release/version.sh); local builds show the project.yml defaults.
enum AppVersion {
    /// `CFBundleShortVersionString`, or `nil` if it is missing, empty or not a string.
    static func shortVersion(in infoDictionary: [String: Any]?) -> String? {
        nonEmptyString(infoDictionary?["CFBundleShortVersionString"])
    }

    /// `CFBundleVersion`, or `nil` if it is missing, empty or not a string.
    static func buildNumber(in infoDictionary: [String: Any]?) -> String? {
        nonEmptyString(infoDictionary?["CFBundleVersion"])
    }

    /// "Gesto 0.1.0 (482)"; "Gesto 0.1.0" without a build number; "Gesto" without a version.
    static func menuTitle(for infoDictionary: [String: Any]?) -> String {
        guard let version = shortVersion(in: infoDictionary) else { return "Gesto" }
        guard let build = buildNumber(in: infoDictionary) else { return "Gesto \(version)" }
        return "Gesto \(version) (\(build))"
    }

    private static func nonEmptyString(_ value: Any?) -> String? {
        guard let string = value as? String, !string.isEmpty else { return nil }
        return string
    }
}
