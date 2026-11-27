import Testing
@testable import GestoLinuxKit

@Suite("DeviceCapabilities")
struct DeviceCapabilitiesTests {
    private static func usbMouse(name: String = "Logitech USB Optical Mouse") -> DeviceCapabilities {
        DeviceCapabilities(
            name: name, busType: 0x03, vendor: 0x046d, product: 0xc077, version: 0x0111,
            eventTypes: EvdevBitSet(bits: [Int(EventType.syn), Int(EventType.key), Int(EventType.rel), Int(EventType.msc)]),
            keys: EvdevBitSet(bits: [Int(EventCode.btnLeft), Int(EventCode.btnRight), Int(EventCode.btnMiddle)]),
            relativeAxes: EvdevBitSet(bits: [
                Int(EventCode.relX), Int(EventCode.relY), Int(EventCode.relWheel), Int(EventCode.relWheelHiRes),
            ]),
            miscEvents: EvdevBitSet(bits: [Int(EventCode.mscScan)]),
            properties: EvdevBitSet(bits: [])
        )
    }

    @Test func usbMouseIsMouse() {
        #expect(Self.usbMouse().role == .mouse)
    }

    @Test func touchpadIsOther() {
        var touchpad = Self.usbMouse(name: "Synaptics Touchpad")
        touchpad.eventTypes = EvdevBitSet(bits: [Int(EventType.syn), Int(EventType.key), Int(EventType.abs)])
        touchpad.keys = EvdevBitSet(bits: [Int(EventCode.btnLeft), Int(EventCode.btnRight), Int(EventCode.btnToolFinger), Int(EventCode.btnTouch)])
        #expect(touchpad.role == .other)
    }

    @Test func keyboardIsOther() {
        var keyboard = Self.usbMouse(name: "AT Translated Set 2 keyboard")
        keyboard.eventTypes = EvdevBitSet(bits: [Int(EventType.syn), Int(EventType.key)])
        keyboard.keys = EvdevBitSet(bits: Array(1...120))
        keyboard.relativeAxes = EvdevBitSet(bits: [])
        #expect(keyboard.role == .other)
    }

    @Test(arguments: [16, 28, 30, 44, 57])
    func combinedKeyboardAndMouseIsOther(typingKey: Int) {
        var combo = Self.usbMouse(name: "Logitech K400 Plus")
        combo.keys = EvdevBitSet(bits: [Int(EventCode.btnLeft), Int(EventCode.btnRight), typingKey])
        #expect(combo.hasPointerMotion)
        #expect(combo.hasKeyboardKeys)
        #expect(combo.role == .other)
    }

    @Test func mouseWithMediaKeysIsStillMouse() {
        // Gaming mice report extra buttons (BTN_SIDE, BTN_EXTRA, KEY_VOLUMEUP...) but no typing keys.
        var mouse = Self.usbMouse()
        mouse.keys = EvdevBitSet(bits: [Int(EventCode.btnLeft), Int(EventCode.btnRight), 0x113, 0x114, 115, 114])
        #expect(!mouse.hasKeyboardKeys)
        #expect(mouse.role == .mouse)
    }

    @Test func ownDeviceWinsOverKeyboardKeys() {
        var twin = Self.usbMouse(name: VirtualDeviceIdentity.keyboardName)
        twin.keys = EvdevBitSet(bits: Array(1...248))
        #expect(twin.role == .ownVirtualDevice)
    }

    @Test func mouseWithoutVerticalAxisIsOther() {
        var mouse = Self.usbMouse()
        mouse.relativeAxes = EvdevBitSet(bits: [Int(EventCode.relX)])
        #expect(!mouse.hasPointerMotion)
        #expect(mouse.role == .other)
    }

    @Test func nameWithControlCharactersIsSanitized() {
        #expect(DeviceCapabilities.sanitizedName("Evil\u{1B}[2J\u{07}Mouse") == "Evil?[2J?Mouse")
        #expect(DeviceCapabilities.sanitizedName("Logitech USB Optical Mouse") == "Logitech USB Optical Mouse")
        #expect(DeviceCapabilities.sanitizedName("Maus Ünïcode 🖱") == "Maus Ünïcode 🖱")
        #expect(DeviceCapabilities.sanitizedName("a\nb\u{2028}c") == "a?b?c")
    }

    @Test func mouseWithoutRightButtonIsOther() {
        var mouse = Self.usbMouse()
        mouse.keys = EvdevBitSet(bits: [Int(EventCode.btnLeft)])
        #expect(mouse.role == .other)
    }

    @Test func ownTwinIsOwnVirtualDevice() {
        let twin = Self.usbMouse(name: VirtualDeviceIdentity.mouseName(mirroring: "Logitech"))
        #expect(twin.role == .ownVirtualDevice)
        #expect(Self.usbMouse(name: VirtualDeviceIdentity.keyboardName).role == .ownVirtualDevice)
    }

    @Test func trackPointIsMouse() {
        // A TrackPoint is a pointing stick with relative motion and buttons; Gesto treats it as a mouse.
        var stick = Self.usbMouse(name: "TPPS/2 Elan TrackPoint")
        stick.properties = EvdevBitSet(bits: [5]) // INPUT_PROP_POINTING_STICK
        #expect(stick.role == .mouse)
    }

    @Test func specMirrorsKeysAxesMiscAndProperties() {
        var source = Self.usbMouse()
        source.properties = EvdevBitSet(bits: [5])
        let spec = VirtualDeviceSpec(mirroring: source)
        #expect(spec.keys == [EventCode.btnLeft, EventCode.btnRight, EventCode.btnMiddle])
        #expect(spec.relativeAxes == [EventCode.relX, EventCode.relY, EventCode.relWheel, EventCode.relWheelHiRes])
        #expect(spec.miscEvents == [EventCode.mscScan])
        #expect(spec.properties == [5])
    }

    @Test func specLimitsEventTypes() {
        var source = Self.usbMouse()
        source.eventTypes = EvdevBitSet(bits: [0, 1, 2, 3, 4, 5, 17])
        let spec = VirtualDeviceSpec(mirroring: source)
        #expect(spec.eventTypes == [EventType.syn, EventType.key, EventType.rel, EventType.msc])
    }

    @Test func specIsVirtualBusWithCopiedIds() {
        let spec = VirtualDeviceSpec(mirroring: Self.usbMouse())
        #expect(spec.busType == EventCode.busVirtual)
        #expect(spec.vendor == 0x046d)
        #expect(spec.product == 0xc077)
        #expect(spec.version == 0x0111)
        #expect(spec.name == "Gesto virtual mouse: Logitech USB Optical Mouse")
    }

    @Test func specRejectsAbsoluteEvents() {
        let spec = VirtualDeviceSpec(mirroring: Self.usbMouse())
        #expect(!spec.forwards(InputEvent(type: EventType.abs, code: 0, value: 5)))
        #expect(spec.forwards(InputEvent(type: EventType.rel, code: EventCode.relX, value: 5)))
    }

    @Test func mouseNameIsCappedAtSeventyNineBytesOnCharacterBoundary() {
        let name = VirtualDeviceIdentity.mouseName(mirroring: String(repeating: "ä", count: 100))
        #expect(name.utf8.count <= 79)
        #expect(name.hasPrefix(VirtualDeviceIdentity.namePrefix))
        // Every remaining character is a whole "ä": the cut never splits a multibyte character.
        #expect(name.dropFirst("Gesto virtual mouse: ".count).allSatisfy { $0 == "ä" })
    }
}
