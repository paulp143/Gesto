import Testing
@testable import GestoLinuxKit

@Suite("Chromium browsers")
struct ChromiumBrowsersTests {
    @Test(arguments: [
        "brave-browser", "Brave-browser", "com.brave.Browser", "google-chrome", "Google-chrome", "com.google.Chrome",
        "chromium", "Chromium-browser", "org.chromium.Chromium", "microsoft-edge", "com.microsoft.Edge",
        "vivaldi-stable", "com.vivaldi.Vivaldi", "opera", "Opera", "com.opera.Opera",
    ])
    func listedBrowsersAreChromium(_ identifier: String) {
        #expect(ChromiumBrowsers.contains(identifier))
    }

    @Test(arguments: [
        "firefox", "org.gnome.Nautilus", "com.microsoft.VSCode", "Code", "", "brave", "brave-browser-x", "chrome-remote",
        "gesto-agent",
    ])
    func otherAppsAreNot(_ identifier: String) {
        #expect(!ChromiumBrowsers.contains(identifier))
    }

    @Test func onlyBraveIsTested() {
        #expect(ChromiumBrowsers.isTested("brave-browser"))
        #expect(ChromiumBrowsers.isTested("Brave-browser"))
        for identifier in ["google-chrome", "chromium", "microsoft-edge", "vivaldi-stable", "opera", "com.brave.Browser"] {
            #expect(ChromiumBrowsers.contains(identifier))
            #expect(!ChromiumBrowsers.isTested(identifier), "\(identifier) was never recorded")
        }
        #expect(!ChromiumBrowsers.isTested("firefox"))
    }

    @Test func theBraveProfileWindowClassIsOneOfThem() {
        // The identifier that the profile of Brave is matched by (Resources/profiles/brave-browser.json).
        #expect(ChromiumBrowsers.contains("brave-browser"))
    }
}
