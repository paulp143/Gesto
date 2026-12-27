import Foundation
import Testing
@testable import GestoCore

/// The "Als Browser behandeln" marker of a stored app profile (1.7.0): stored only when set, read leniently.
@Suite("Browser marker of stored profiles")
struct BrowserProfileMarkTests {
    private func settings(with profile: StoredAppProfile) -> GestoSettings {
        var settings = GestoSettings()
        settings.appProfiles = [profile]
        return settings
    }

    private func encodedText(_ settings: GestoSettings) throws -> String {
        String(decoding: try settings.encodedData(), as: UTF8.self)
    }

    @Test("a marked profile is written with browser true")
    func markedIsWritten() throws {
        let profile = try #require(StoredAppProfile(bundleIdentifier: "org.example.browser", name: "Example", isBrowser: true))
        let text = try encodedText(settings(with: profile))
        #expect(text.contains("\"browser\":true"))
    }

    @Test("an unmarked profile has no browser key, so earlier versions read the same file")
    func unmarkedHasNoKey() throws {
        let profile = try #require(StoredAppProfile(bundleIdentifier: "org.example.editor", name: "Example"))
        let text = try encodedText(settings(with: profile))
        #expect(!text.contains("browser"))
    }

    @Test("the marker survives a write and a read")
    func roundTrip() throws {
        let profile = try #require(StoredAppProfile(bundleIdentifier: "org.example.browser", name: "Example", isBrowser: true))
        let decoded = GestoSettings.decoded(from: try settings(with: profile).encodedData())
        #expect(decoded.appProfile(forBundleIdentifier: "org.example.browser")?.isBrowser == true)
    }

    @Test("a value that is not a boolean reads as not a browser")
    func invalidValueIsFalse() throws {
        let json = Data(#"{"appProfiles":[{"bundleIdentifier":"org.example.browser","browser":"yes","name":"Example"}]}"#.utf8)
        let decoded = GestoSettings.decoded(from: json)
        #expect(decoded.appProfile(forBundleIdentifier: "org.example.browser")?.isBrowser == false)
    }

    @Test("a deleted profile is never a browser")
    func deletedIsNeverBrowser() throws {
        let profile = try #require(StoredAppProfile(bundleIdentifier: "org.example.browser", name: "Example", isDeleted: true, isBrowser: true))
        #expect(profile.isBrowser == false)
    }
}
