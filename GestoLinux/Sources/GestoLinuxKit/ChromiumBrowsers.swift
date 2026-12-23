/// The browsers whose page the agent can read over the accessibility bus (issue #336). They all build on Chromium and
/// expose the same tree, so one rule covers them. Only Brave was recorded and tested; the identifiers of the others
/// are the ones the browsers are known to report (the window class under X11, the application id under Wayland, and
/// the Flatpak ids), and the others are named "not tested" wherever the user sees them.
public enum ChromiumBrowsers {
    /// Lower case; an identifier is compared without regard to case.
    private static let identifiers: Set<String> = [
        "brave-browser", "com.brave.browser",
        "google-chrome", "google-chrome-stable", "com.google.chrome",
        "chromium", "chromium-browser", "org.chromium.chromium",
        "microsoft-edge", "microsoft-edge-stable", "com.microsoft.edge",
        "vivaldi", "vivaldi-stable", "com.vivaldi.vivaldi",
        "opera", "com.opera.opera",
    ]

    /// The one browser that was recorded: its tree is the fixture of the tests.
    private static let tested: Set<String> = ["brave-browser"]

    /// `true` if `identifier` (the app identifier of a window) is a Chromium browser.
    public static func contains(_ identifier: String) -> Bool {
        identifiers.contains(identifier.lowercased())
    }

    /// `true` for the browsers that were recorded and tested, which is Brave only.
    public static func isTested(_ identifier: String) -> Bool {
        tested.contains(identifier.lowercased())
    }
}
