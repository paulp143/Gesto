import Foundation
import GestoCore
import Testing

@MainActor
@Suite("BrowserSiteReader")
struct BrowserSiteReaderTests {
    @Test("the supported browsers are exactly Safari, Chrome and Brave")
    func supportedBrowserIdentifiers() {
        #expect(Set(SupportedBrowser.allCases.map(\.rawValue)) == ["com.apple.Safari", "com.google.Chrome", "com.brave.Browser"])
    }

    @Test("only Chromium browsers enable manual accessibility")
    func manualAccessibilityPerBrowser() {
        #expect(SupportedBrowser.safari.enablesManualAccessibility == false)
        #expect(SupportedBrowser.chrome.enablesManualAccessibility == true)
        #expect(SupportedBrowser.brave.enablesManualAccessibility == true)
    }

    @Test(
        "the host of an http(s) URL is taken, nothing else",
        arguments: [
            ("https://www.example.com/a?b#c", "www.example.com"),
            ("http://user:pw@sub.example.com:8080/", "sub.example.com"),
            ("http://[::1]:8080/", "::1"),
            ("HTTPS://Example.COM./p", "Example.COM."),
        ]
    )
    func hostFromHTTPURLs(_ raw: String, _ expected: String) throws {
        let url = try #require(URL(string: raw))
        #expect(SupportedBrowser.pageHost(from: url) == expected)
    }

    @Test(
        "other schemes give no host",
        arguments: ["about:blank", "file:///tmp/a", "chrome://newtab/", "data:text/html,x", "favorites://"]
    )
    func hostFromOtherSchemesIsNil(_ raw: String) throws {
        let url = try #require(URL(string: raw))
        #expect(SupportedBrowser.pageHost(from: url) == nil)
    }
}
