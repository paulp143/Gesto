import Foundation
import Testing
@testable import GestoLinuxKit

/// WM_CLASS parsing with recorded property bytes (issue #169) and session detection.
@Suite("Active app")
struct ActiveAppTests {
    struct Fixture: Decodable, Sendable {
        let name: String
        let base64: String
        let expected: String?
    }

    static func fixtures() throws -> [Fixture] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/wm-class.json")
        return try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: url))
    }

    @Test func fixturesDecode() throws {
        let fixtures = try Self.fixtures()
        #expect(!fixtures.isEmpty)
        for fixture in fixtures {
            let bytes = [UInt8](try #require(Data(base64Encoded: fixture.base64), "\(fixture.name)"))
            #expect(WMClass.appIdentifier(fromProperty: bytes) == fixture.expected, "\(fixture.name)")
        }
    }

    @Test func missingTrailingNul() {
        #expect(WMClass.appIdentifier(fromProperty: Array("Navigator\0firefox".utf8)) == "firefox")
    }

    @Test func classIsTrimmed() {
        #expect(WMClass.appIdentifier(fromProperty: Array("app\0 Code \0".utf8)) == "Code")
    }

    @Test(arguments: [
        (["XDG_SESSION_TYPE": "x11"], LinuxSession.x11),
        (["XDG_SESSION_TYPE": "Wayland", "DISPLAY": ":0"], .wayland),
        (["WAYLAND_DISPLAY": "wayland-0", "DISPLAY": ":0"], .wayland),
        (["DISPLAY": ":0"], .x11),
        ([:], .unknown),
    ])
    func sessionDetection(environment: [String: String], expected: LinuxSession) {
        #expect(LinuxSession(environment: environment) == expected)
    }

    @Test func onlyX11SupportsActiveAppAndOverlay() {
        #expect(LinuxSession.x11.supportsActiveApp && LinuxSession.x11.supportsOverlay)
        #expect(!LinuxSession.wayland.supportsActiveApp && !LinuxSession.wayland.supportsOverlay)
        #expect(!LinuxSession.unknown.supportsActiveApp)
    }

    @MainActor @Test func noActiveAppSourceIsAlwaysNil() {
        let source = NoActiveAppSource()
        #expect(source.currentAppIdentifier == nil)
        #expect(!source.start { _ in Issue.record("must not call back") })
        source.stop()
    }
}

/// The window rule of the search menu (issue #230).
@Suite("Files window rule")
struct FilesWindowRuleTests {
    @Test func aNewNautilusWindowIsAccepted() {
        #expect(FilesWindowRule.accepts(ActiveWindow(id: 20, appIdentifier: "org.gnome.Nautilus"), source: 10))
        #expect(FilesWindowRule.accepts(ActiveWindow(id: 20, appIdentifier: "org.gnome.nautilus"), source: 10))
    }

    @Test func theSourceWindowIsRefusedEvenIfItIsNautilus() {
        #expect(!FilesWindowRule.accepts(ActiveWindow(id: 10, appIdentifier: "org.gnome.Nautilus"), source: 10))
    }

    @Test func otherAppsAreRefused() {
        #expect(!FilesWindowRule.accepts(ActiveWindow(id: 20, appIdentifier: "gedit"), source: 10))
        #expect(!FilesWindowRule.accepts(ActiveWindow(id: 20, appIdentifier: nil), source: 10))
    }

    @Test func aWindowWithoutAnIdIsRefused() {
        #expect(!FilesWindowRule.accepts(ActiveWindow(id: 0, appIdentifier: "org.gnome.Nautilus"), source: 10))
    }
}
