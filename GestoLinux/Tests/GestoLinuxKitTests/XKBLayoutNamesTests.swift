import Testing
@testable import GestoLinuxKit

@Suite("XKBLayoutNames")
struct XKBLayoutNamesTests {
    private static func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

    @Test func rulesNamesSplitsLayouts() {
        #expect(XKBLayoutNames.layouts(fromRulesNames: Self.bytes("evdev\0pc105\0de,us\0\0\0")) == ["de", "us"])
    }

    @Test func rulesNamesTrimsAndDropsEmptyEntries() {
        #expect(XKBLayoutNames.layouts(fromRulesNames: Self.bytes("evdev\0pc105\0 de , ,us\0nodeadkeys\0\0")) == ["de", "us"])
    }

    @Test func missingFieldsGiveEmpty() {
        #expect(XKBLayoutNames.layouts(fromRulesNames: Self.bytes("evdev\0")).isEmpty)
        #expect(XKBLayoutNames.layouts(fromRulesNames: []).isEmpty)
    }

    @Test func defaultKeyboardFileQuotedAndUnquoted() {
        let quoted = """
        # KEYBOARD CONFIGURATION FILE
        XKBMODEL="pc105"
        XKBLAYOUT="de"
        XKBVARIANT=""
        """
        #expect(XKBLayoutNames.layout(fromDefaultKeyboardFile: quoted) == "de")
        #expect(XKBLayoutNames.layout(fromDefaultKeyboardFile: "XKBLAYOUT=us,de\n") == "us")
        #expect(XKBLayoutNames.layout(fromDefaultKeyboardFile: "# XKBLAYOUT=\"de\"\nXKBMODEL=pc105\n") == nil)
        #expect(XKBLayoutNames.layout(fromDefaultKeyboardFile: "XKBLAYOUT=\"\"\n") == nil)
    }

    @Test func overrideWinsAndInvalidOverrideIgnored() {
        #expect(XKBLayoutNames.resolve(override: "us", x11Layout: "de", systemDefault: "de") == .us)
        #expect(XKBLayoutNames.resolve(override: "de", x11Layout: "us", systemDefault: nil) == .german)
        #expect(XKBLayoutNames.resolve(override: "fr", x11Layout: "de", systemDefault: nil) == .german)
        #expect(XKBLayoutNames.resolve(override: nil, x11Layout: nil, systemDefault: "de") == .german)
    }

    @Test func fallsBackToUS() {
        #expect(XKBLayoutNames.resolve(override: nil, x11Layout: nil, systemDefault: nil) == .us)
        #expect(XKBLayoutNames.resolve(override: "", x11Layout: "", systemDefault: "") == .us)
    }
}
