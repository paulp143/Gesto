import Foundation
import Testing

@Suite("App version")
struct AppVersionTests {
    @Test("Full version and build number")
    func fullTitle() {
        let info: [String: Any] = ["CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "482"]
        #expect(AppVersion.menuTitle(for: info) == "Gesto 0.1.0 (482)")
    }

    @Test("Title without build number")
    func titleWithoutBuild() {
        let info: [String: Any] = ["CFBundleShortVersionString": "0.1.0"]
        #expect(AppVersion.menuTitle(for: info) == "Gesto 0.1.0")
    }

    @Test("Empty build number is treated as missing")
    func titleWithEmptyBuild() {
        let info: [String: Any] = ["CFBundleShortVersionString": "0.1.0", "CFBundleVersion": ""]
        #expect(AppVersion.menuTitle(for: info) == "Gesto 0.1.0")
    }

    @Test("Missing dictionary falls back to the plain name")
    func titleWithoutDictionary() {
        #expect(AppVersion.menuTitle(for: nil) == "Gesto")
    }

    @Test("Build number without short version falls back to the plain name")
    func titleWithoutShortVersion() {
        let info: [String: Any] = ["CFBundleVersion": "7"]
        #expect(AppVersion.menuTitle(for: info) == "Gesto")
    }

    @Test("Non-string values are ignored")
    func nonStringValuesAreIgnored() {
        let info: [String: Any] = [
            "CFBundleShortVersionString": NSNumber(value: 1),
            "CFBundleVersion": NSNumber(value: 2),
        ]
        #expect(AppVersion.shortVersion(in: info) == nil)
        #expect(AppVersion.buildNumber(in: info) == nil)
        #expect(AppVersion.menuTitle(for: info) == "Gesto")
    }

    @Test("Accessors return the raw values")
    func accessors() {
        let info: [String: Any] = ["CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "482"]
        #expect(AppVersion.shortVersion(in: info) == "0.1.0")
        #expect(AppVersion.buildNumber(in: info) == "482")
    }
}
