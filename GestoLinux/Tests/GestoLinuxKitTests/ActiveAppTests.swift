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
        (["XDG_SESSION_TYPE": "wayland", "XDG_CURRENT_DESKTOP": "GNOME"], .gnomeWayland),
        (["XDG_SESSION_TYPE": "wayland", "XDG_CURRENT_DESKTOP": "zorin:GNOME"], .gnomeWayland),
        (["WAYLAND_DISPLAY": "wayland-0", "XDG_CURRENT_DESKTOP": "ubuntu:GNOME"], .gnomeWayland),
        (["XDG_SESSION_TYPE": "wayland", "XDG_CURRENT_DESKTOP": "KDE"], .wayland),
        (["XDG_SESSION_TYPE": "wayland", "XDG_CURRENT_DESKTOP": "GNOME-Flashback"], .wayland),
        (["XDG_SESSION_TYPE": "x11", "XDG_CURRENT_DESKTOP": "GNOME"], .x11),
        (["DISPLAY": ":0", "XDG_CURRENT_DESKTOP": "GNOME"], .x11),
        (["XDG_CURRENT_DESKTOP": "GNOME"], .unknown),
    ])
    func sessionDetection(environment: [String: String], expected: LinuxSession) {
        #expect(LinuxSession(environment: environment) == expected)
    }

    @Test func x11AndGnomeWaylandKnowTheActiveAppButOnlyX11DrawsItself() {
        #expect(LinuxSession.x11.supportsActiveApp && LinuxSession.x11.supportsOverlay)
        #expect(LinuxSession.gnomeWayland.supportsActiveApp && !LinuxSession.gnomeWayland.supportsOverlay)
        #expect(!LinuxSession.wayland.supportsActiveApp && !LinuxSession.wayland.supportsOverlay)
        #expect(!LinuxSession.unknown.supportsActiveApp)
    }

    @Test(arguments: [
        (LinuxSession.x11, false), (.wayland, true), (.gnomeWayland, true), (.unknown, false),
    ])
    func bothWaylandSessionsAreWayland(session: LinuxSession, expected: Bool) {
        #expect(session.isWayland == expected)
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

    @Test func aDialogIsRefusedEvenIfItIsNautilus() {
        #expect(!FilesWindowRule.accepts(ActiveWindow(id: 20, appIdentifier: "org.gnome.Nautilus", isNormal: false), source: 10))
    }

    @Test func aWindowWithoutAnIdIsRefused() {
        #expect(!FilesWindowRule.accepts(ActiveWindow(id: 0, appIdentifier: "org.gnome.Nautilus"), source: 10))
    }
}

@Suite("ActiveWindow.isNormalWindow")
struct ActiveWindowNormalTests {
    private static let normal: UInt32 = 301
    private static let dialog: UInt32 = 302

    @Test func atomsAreDecodedLittleEndian() {
        // 302 = 0x012E, 301 = 0x012D
        #expect(ActiveWindow.atoms(fromPropertyBytes: [0x2E, 0x01, 0, 0, 0x2D, 0x01, 0, 0]) == [302, 301])
        // Every byte position counts, not only the low two.
        #expect(ActiveWindow.atoms(fromPropertyBytes: [0x01, 0x02, 0x03, 0x04]) == [0x0403_0201])
    }

    @Test func aTrailingPartialWordIsIgnored() {
        #expect(ActiveWindow.atoms(fromPropertyBytes: [0x2E, 0x01, 0, 0, 0xFF, 0xFF, 0xFF]) == [302])
        #expect(ActiveWindow.atoms(fromPropertyBytes: [1, 2, 3]).isEmpty)
        #expect(ActiveWindow.atoms(fromPropertyBytes: []).isEmpty)
    }

    @Test func aPlainWindowWithoutATypeIsNormal() {
        #expect(ActiveWindow.isNormalWindow(hasTransientFor: false, windowTypes: [], normalType: Self.normal))
    }

    @Test func aWindowTypedNormalIsNormal() {
        #expect(ActiveWindow.isNormalWindow(hasTransientFor: false, windowTypes: [Self.normal], normalType: Self.normal))
        #expect(ActiveWindow.isNormalWindow(hasTransientFor: false, windowTypes: [Self.dialog, Self.normal], normalType: Self.normal))
    }

    @Test func otherTypesAreNotNormal() {
        #expect(!ActiveWindow.isNormalWindow(hasTransientFor: false, windowTypes: [Self.dialog], normalType: Self.normal))
    }

    @Test func aTransientWindowIsNeverNormal() {
        #expect(!ActiveWindow.isNormalWindow(hasTransientFor: true, windowTypes: [], normalType: Self.normal))
        #expect(!ActiveWindow.isNormalWindow(hasTransientFor: true, windowTypes: [Self.normal], normalType: Self.normal))
    }
}

@Suite("LinuxModifierMask")
struct LinuxModifierMaskTests {
    @Test(arguments: [UInt16(0x01), 0x04, 0x08, 0x20, 0x40, 0x80])
    func eachRealModifierAloneBlocksTyping(mask: UInt16) {
        #expect(LinuxModifierMask.blocksTyping(mask))
    }

    @Test(arguments: [UInt16(0), 0x02, 0x10, 0x12, 0x100])
    func lockKeysAndMouseButtonsDoNotBlockTyping(mask: UInt16) {
        #expect(!LinuxModifierMask.blocksTyping(mask))
    }

    @Test func aModifierBesideCapsLockStillBlocks() {
        #expect(LinuxModifierMask.blocksTyping(0x02 | 0x80))
    }
}
