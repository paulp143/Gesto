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

    @Test("The bundle name replaces the default name (Debug builds are Gesto Debug)")
    func titleWithBundleName() {
        let info: [String: Any] = [
            "CFBundleName": "Gesto Debug", "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "482",
        ]
        #expect(AppVersion.menuTitle(for: info) == "Gesto Debug 0.1.0 (482)")
    }

    @Test("Bundle name without a version is the whole title")
    func titleWithBundleNameOnly() {
        let info: [String: Any] = ["CFBundleName": "Gesto Debug"]
        #expect(AppVersion.menuTitle(for: info) == "Gesto Debug")
    }

    @Test("Empty bundle name falls back to Gesto")
    func titleWithEmptyBundleName() {
        let info: [String: Any] = ["CFBundleName": "", "CFBundleShortVersionString": "0.1.0"]
        #expect(AppVersion.menuTitle(for: info) == "Gesto 0.1.0")
    }

    @Test("Details carry name, version and build")
    func detailsCarryNameVersionAndBuild() {
        let info: [String: Any] = [
            "CFBundleName": "Gesto Debug", "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "482",
        ]
        #expect(AppVersion.details(in: info) == AppVersionDetails(name: "Gesto Debug", version: "0.1.0", build: "482"))
    }

    @Test("Details without a dictionary are the plain name")
    func detailsWithoutDictionary() {
        #expect(AppVersion.details(in: nil) == AppVersionDetails(name: "Gesto", version: nil, build: nil))
    }

    @Test("Empty values in the details are missing")
    func emptyValuesAreMissing() {
        let info: [String: Any] = ["CFBundleName": "", "CFBundleShortVersionString": "", "CFBundleVersion": ""]
        #expect(AppVersion.details(in: info) == AppVersionDetails(name: "Gesto", version: nil, build: nil))
    }

    @Test("The name falls back to Gesto")
    func nameFallsBackToGesto() {
        #expect(AppVersion.name(in: nil) == "Gesto")
        #expect(AppVersion.name(in: ["CFBundleName": NSNumber(value: 7)]) == "Gesto")
        #expect(AppVersion.name(in: ["CFBundleName": "Gesto Debug"]) == "Gesto Debug")
    }

    @Test("Bundle name that is not a string falls back to Gesto")
    func titleWithNonStringBundleName() {
        let info: [String: Any] = ["CFBundleName": NSNumber(value: 7), "CFBundleShortVersionString": "0.1.0"]
        #expect(AppVersion.menuTitle(for: info) == "Gesto 0.1.0")
    }
}
