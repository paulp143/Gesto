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

    // MARK: Text layout (issue #230)

    @Test func firstVariantIsTheFourthFieldsFirstPart() {
        #expect(XKBLayoutNames.firstVariant(fromRulesNames: Self.bytes("evdev\0pc105\0de,us\0nodeadkeys,\0\0")) == "nodeadkeys")
        #expect(XKBLayoutNames.firstVariant(fromRulesNames: Self.bytes("evdev\0pc105\0de\0 nodeadkeys \0\0")) == "nodeadkeys")
    }

    @Test func firstVariantKeepsEmptyPartsSoALaterVariantIsNotTheFirst() {
        #expect(XKBLayoutNames.firstVariant(fromRulesNames: Self.bytes("evdev\0pc105\0us,de\0,nodeadkeys\0\0")) == "")
    }

    @Test func firstVariantIsEmptyWithoutTheField() {
        #expect(XKBLayoutNames.firstVariant(fromRulesNames: Self.bytes("evdev\0pc105\0de")) == "")
        #expect(XKBLayoutNames.firstVariant(fromRulesNames: []) == "")
    }

    @Test func textLayoutAcceptsUSAndGermanWithoutAVariant() {
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["us"], x11Variant: "") == .us)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["de"], x11Variant: "") == .german)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["at"], x11Variant: nil) == .german)
    }

    @Test func textLayoutAcceptsNoDeadKeysFromEitherSource() {
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["de"], x11Variant: "nodeadkeys") == .german)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["de(nodeadkeys)"], x11Variant: "") == .german)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: [" DE "], x11Variant: " NoDeadKeys ") == .german)
    }

    @Test func textLayoutRefusesOtherVariants() {
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["de"], x11Variant: "dvorak") == nil)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["de(neo)"], x11Variant: "") == nil)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["us"], x11Variant: "dvorak") == nil)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["us"], x11Variant: "intl") == nil)
    }

    @Test func textLayoutRefusesOtherLayoutsAndMissingOnes() {
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["fr"], x11Variant: "") == nil)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: [], x11Variant: nil) == nil)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: [""], x11Variant: "") == nil)
    }

    @Test func textLayoutOverrideWinsEvenOverAnUnknownLayout() {
        #expect(XKBLayoutNames.textLayout(override: "de", x11Layouts: ["fr"], x11Variant: "") == .german)
        #expect(XKBLayoutNames.textLayout(override: " US ", x11Layouts: ["de"], x11Variant: "neo") == .us)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: [], x11Variant: nil) == nil)
    }

    @Test func textLayoutRefusesSeveralLayouts() {
        // The active group of a multi-layout setup is not read, so the layout in use is unknown.
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["de", "us"], x11Variant: "") == nil)
        #expect(XKBLayoutNames.textLayout(override: nil, x11Layouts: ["us", "de"], x11Variant: "") == nil)
        #expect(XKBLayoutNames.textLayout(override: "de", x11Layouts: ["de", "us"], x11Variant: "") == .german)
    }

    @Test func textLayoutIgnoresAnInvalidOverride() {
        #expect(XKBLayoutNames.textLayout(override: "fr", x11Layouts: ["de"], x11Variant: "") == .german)
        #expect(XKBLayoutNames.textLayout(override: "fr", x11Layouts: ["fr"], x11Variant: "") == nil)
    }
}
