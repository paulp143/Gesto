#if os(Linux)
import CLinuxInput
import GestoCore
import Testing
import GestoLinuxKit

/// Pins the numbers the Swift side hard-codes (GestoLinuxKit) to the kernel's own headers.
/// The Docker container is arm64 and the target laptops are probably x86_64; the 64-bit layouts match.
@Suite("Kernel constants")
struct KernelConstantsTests {
    @Test func inputEventIsTwentyFourBytes() {
        #expect(gesto_input_event_size() == 24)
    }

    @Test func requestNumbers() {
        #expect(gesto_request_evdev_grab() == 0x4004_4590)
        #expect(gesto_request_uinput_set_evbit() == 0x4004_5564)
        #expect(gesto_request_uinput_dev_setup() == 0x405c_5503)
        #expect(gesto_request_uinput_dev_create() == 0x5501)
    }

    @Test func kitEventCodesMatchKernelMacros() {
        #expect(EventType.syn == UInt16(EV_SYN))
        #expect(EventType.key == UInt16(EV_KEY))
        #expect(EventType.rel == UInt16(EV_REL))
        #expect(EventType.abs == UInt16(EV_ABS))
        #expect(EventType.msc == UInt16(EV_MSC))
        #expect(EventCode.synReport == UInt16(SYN_REPORT))
        #expect(EventCode.synDropped == UInt16(SYN_DROPPED))
        #expect(EventCode.relX == UInt16(REL_X))
        #expect(EventCode.relY == UInt16(REL_Y))
        #expect(EventCode.relHWheel == UInt16(REL_HWHEEL))
        #expect(EventCode.relWheel == UInt16(REL_WHEEL))
        #expect(EventCode.relWheelHiRes == UInt16(REL_WHEEL_HI_RES))
        #expect(EventCode.relHWheelHiRes == UInt16(REL_HWHEEL_HI_RES))
        #expect(EventCode.btnLeft == UInt16(BTN_LEFT))
        #expect(EventCode.btnRight == UInt16(BTN_RIGHT))
        #expect(EventCode.btnMiddle == UInt16(BTN_MIDDLE))
        #expect(EventCode.btnSide == UInt16(BTN_SIDE))
        #expect(EventCode.btnTask == UInt16(BTN_TASK))
        #expect(EventCode.keyEsc == UInt16(KEY_ESC))
        #expect(EventCode.btnMiddle == UInt16(BTN_MIDDLE))
        #expect(EventCode.btnToolFinger == UInt16(BTN_TOOL_FINGER))
        #expect(EventCode.btnTouch == UInt16(BTN_TOUCH))
        #expect(EventCode.mscScan == UInt16(MSC_SCAN))
        #expect(EventCode.busVirtual == UInt16(BUS_VIRTUAL))
    }

    @Test func kitKeyCodesMatchKernelMacros() {
        #expect(LinuxKeyCode.leftCtrl == UInt16(KEY_LEFTCTRL))
        #expect(LinuxKeyCode.leftShift == UInt16(KEY_LEFTSHIFT))
        #expect(LinuxKeyCode.leftAlt == UInt16(KEY_LEFTALT))
        #expect(LinuxKeyCode.leftMeta == UInt16(KEY_LEFTMETA))
        #expect(LinuxKeyCode.code(for: "w") == UInt16(KEY_W))
        #expect(LinuxKeyCode.code(for: "z") == UInt16(KEY_Z))
        #expect(LinuxKeyCode.code(for: "[") == UInt16(KEY_LEFTBRACE))
        #expect(LinuxKeyCode.code(for: "\\") == UInt16(KEY_BACKSLASH))
        #expect(LinuxKeyCode.code(for: "`") == UInt16(KEY_GRAVE))
        #expect(LinuxKeyCode.code(for: "0") == UInt16(KEY_0))
        #expect(LinuxKeyCode.code(for: "1") == UInt16(KEY_1))
        #expect(LinuxKeyCode.code(for: "/") == UInt16(KEY_SLASH))
        #expect(LinuxKeyCode.code(for: SpecialKey.leftArrow) == UInt16(KEY_LEFT))
        #expect(LinuxKeyCode.code(for: SpecialKey.pageDown) == UInt16(KEY_PAGEDOWN))
        #expect(LinuxKeyCode.code(for: SpecialKey.escape) == UInt16(KEY_ESC))
        #expect(LinuxKeyCode.code(for: SpecialKey.tab) == UInt16(KEY_TAB))
        #expect(LinuxKeyCode.code(for: SpecialKey.space) == UInt16(KEY_SPACE))
        #expect(LinuxKeyCode.code(for: SpecialKey.backspace) == UInt16(KEY_BACKSPACE))
        #expect(LinuxKeyCode.virtualKeyboardKeys.upperBound == UInt16(KEY_MICMUTE))
    }
}
#endif
