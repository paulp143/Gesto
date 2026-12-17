import AppKit

/// Decides whether an app builds its Accessibility tree only on request (Chromium, Electron, CEF), so the
/// selection reader may set `AXManualAccessibility` (issue #307). Looks at the app bundle's frameworks once
/// per PID and only on the failure path; new apps need no code change.
@MainActor
final class ChromiumAppDetector {
    /// One cached decision and the bundle ID it was made for.
    struct Decision: Equatable {
        let bundleIdentifier: String?
        let isChromium: Bool
    }

    /// Most PIDs cached. Reaching it empties the cache.
    static var maximumCachedPIDs: Int { 32 }
    /// Frameworks that always mean a Chromium-based app.
    private static var chromiumFrameworks: Set<String> { ["Electron Framework.framework", "Chromium Embedded Framework.framework"] }
    /// Suffix of the main framework of a Chromium browser ("Google Chrome Framework.framework").
    private static var browserFrameworkSuffix: String { " Framework.framework" }

    /// Cached decision per PID. Read by tests.
    private(set) var cache: [pid_t: Decision] = [:]

    private let bundleURL: @MainActor (pid_t) -> URL?
    private let frameworkNames: @MainActor (URL) -> [String]
    private let directoryExists: @MainActor (URL) -> Bool

    init(
        bundleURL: @escaping @MainActor (pid_t) -> URL? = { NSRunningApplication(processIdentifier: $0)?.bundleURL },
        frameworkNames: @escaping @MainActor (URL) -> [String] = { (try? FileManager.default.contentsOfDirectory(atPath: $0.path)) ?? [] },
        directoryExists: @escaping @MainActor (URL) -> Bool = { url in
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
        }
    ) {
        self.bundleURL = bundleURL
        self.frameworkNames = frameworkNames
        self.directoryExists = directoryExists
    }

    /// Known browsers follow `SupportedBrowser.enablesManualAccessibility`; `com.apple.*` is never inspected;
    /// otherwise the framework layout decides. A different bundle ID for a cached PID is checked again.
    /// A missing bundle URL gives `false` and is not cached.
    func usesChromiumAccessibility(bundleIdentifier: String?, pid: pid_t) -> Bool {
        if let bundleIdentifier, let browser = SupportedBrowser(rawValue: bundleIdentifier) {
            return browser.enablesManualAccessibility
        }
        if let bundleIdentifier, bundleIdentifier.hasPrefix("com.apple.") { return false }
        if let cached = cache[pid], cached.bundleIdentifier == bundleIdentifier { return cached.isChromium }
        guard let bundle = bundleURL(pid) else { return false }
        let frameworks = bundle.appending(path: "Contents/Frameworks", directoryHint: .isDirectory)
        let isChromium = Self.isChromiumLayout(frameworkNames: frameworkNames(frameworks)) { name in
            directoryExists(frameworks.appending(path: name, directoryHint: .isDirectory).appending(path: "Helpers", directoryHint: .isDirectory))
        }
        if cache.count >= Self.maximumCachedPIDs {
            cache.removeAll()
        }
        cache[pid] = Decision(bundleIdentifier: bundleIdentifier, isChromium: isChromium)
        return isChromium
    }

    /// Electron or CEF framework, or a "* Framework.framework" with a `Helpers` directory (Chrome, Brave,
    /// Edge, Vivaldi, Opera).
    static func isChromiumLayout(frameworkNames: [String], hasHelpers: (String) -> Bool) -> Bool {
        if frameworkNames.contains(where: chromiumFrameworks.contains) { return true }
        return frameworkNames.contains { $0.hasSuffix(browserFrameworkSuffix) && hasHelpers($0) }
    }
}
