#if os(Linux)
import CXCB
import Dispatch
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit

/// The keys of a key trigger, read through XInput2 (issue #282). A passive grab on each physical slave keyboard
/// makes the trigger key reach the daemon and nothing else, so no app sees it. The daemon never opens a keyboard
/// device (udev rule #171); everything goes through the X server. Main actor, with its own X connection.
///
/// Constants come from `xcb/xinput.h` of the Ubuntu 22.04 image; the values are written out because the
/// anonymous C enums do not import as typed constants.
@MainActor
public final class X11TriggerKeySource {
    /// XI2 event masks: KeyPress 4, KeyRelease 8, HierarchyChanged 2048 (`XCB_INPUT_XI_EVENT_MASK_*`).
    private static let keyMask: UInt32 = 4 | 8
    private static let hierarchyMask: UInt32 = 2048
    /// Generic event response type (`XCB_GE_GENERIC`) and the XI2 event types we read.
    private static let genericResponse: UInt8 = 35
    private static let keyPressType: UInt16 = 2
    private static let keyReleaseType: UInt16 = 3
    private static let hierarchyType: UInt16 = 11
    /// `XCB_INPUT_KEY_EVENT_FLAGS_KEY_REPEAT`.
    private static let keyRepeatFlag: UInt32 = 65536
    /// `XCB_INPUT_DEVICE_TYPE_SLAVE_KEYBOARD`.
    private static let slaveKeyboardType: UInt16 = 4
    /// `XCB_INPUT_GRAB_TYPE_KEYCODE`, `XCB_INPUT_GRAB_MODE_22_ASYNC`, `XCB_INPUT_GRAB_OWNER_NO_OWNER`.
    private static let grabTypeKeycode: UInt8 = 1
    private static let grabModeAsync: UInt8 = 1
    private static let ownerNoOwner: UInt8 = 0
    /// `XCB_INPUT_DEVICE_ALL` (0) for hierarchy events, `XCB_INPUT_DEVICE_ALL_MASTER` (1) for raw events.
    private static let deviceAll: UInt16 = 0
    private static let deviceAllMaster: UInt16 = 1
    /// RawKeyPress 8192, RawKeyRelease 16384; raw events carry the keycode of the key on any master device.
    private static let rawKeyMask: UInt32 = 8192 | 16384
    private static let rawKeyPressType: UInt16 = 13
    private static let rawKeyReleaseType: UInt16 = 14
    /// `XCB_MAPPING_NOTIFY`: the core event that says the keyboard mapping changed.
    private static let mappingNotifyResponse: UInt8 = 34
    /// X modifier bits Gesto knows (Shift 0, Control 2, Mod1 3, Mod4 6); Lock and the rest are not trigger modifiers.
    private static let trackedModifierBits = [0, 2, 3, 6]
    /// Virtual keyboards that must never be grabbed: our own uinput keyboard and the XTEST one.
    private static let excludedKeyboardNames = [VirtualDeviceIdentity.keyboardName, "Virtual core XTEST keyboard"]

    private struct Grab {
        let device: UInt16
        let detail: UInt32
        let modifiers: [UInt32]
    }

    private let log: @Sendable (String) -> Void
    private let onInput: @MainActor (TriggerKeyInput) -> Void
    private let onUnavailable: @MainActor () -> Void
    private var connection: OpaquePointer?
    private var root: xcb_window_t = 0
    private var readSource: DispatchSourceRead?
    private var grabs: [Grab] = []
    private var trigger: GestureTrigger = .secondaryButtonDrag
    private var isSuspended = false
    /// The actions that wait for the modifiers to come up. After the time limit the raw key events may go too.
    lazy var releases = ModifierReleaseWait(makeTimer: { TaskOneShotTimer() }, onTimeout: { [weak self] in
        self?.updateRawSelection()
    })
    /// Keycode of each modifier key to its X mask bit, from the server's modifier mapping (issue #282).
    private var modifierBits: [UInt32: UInt16] = [:]
    /// X mask bits of the modifiers held now, from the raw key events; valid while the raw events are selected.
    private var heldMask: UInt16 = 0
    /// `true` while the raw key events are selected on all master devices.
    private var rawSelected = false
    /// Device id of Gesto's own uinput keyboard, whose events are never read as trigger input.
    private var ownKeyboardId: UInt16?

    /// `true` once the server accepted XInput 2.2.
    public private(set) var isAvailable = false

    public init(
        log: @escaping @Sendable (String) -> Void,
        onInput: @escaping @MainActor (TriggerKeyInput) -> Void,
        onUnavailable: @escaping @MainActor () -> Void
    ) {
        self.log = log
        self.onInput = onInput
        self.onUnavailable = onUnavailable
    }

    /// Connects and checks XInput 2.2. `false` without a display, without XI2, or on any error.
    public func start() -> Bool {
        if isAvailable { return true }
        var screenNumber: Int32 = 0
        guard let connection = xcb_connect(nil, &screenNumber) else {
            log("no X server for the trigger keys")
            return false
        }
        guard xcb_connection_has_error(connection) == 0 else {
            xcb_disconnect(connection)
            log("no X server for the trigger keys")
            return false
        }
        var screens = xcb_setup_roots_iterator(xcb_get_setup(connection))
        var index: Int32 = 0
        while index < screenNumber, screens.rem > 0 {
            xcb_screen_next(&screens)
            index += 1
        }
        guard screens.rem > 0, let screen = screens.data else {
            xcb_disconnect(connection)
            return false
        }
        let version = xcb_input_xi_query_version_reply(
            connection, xcb_input_xi_query_version(connection, 2, 2), nil
        )
        guard let version else {
            xcb_disconnect(connection)
            log("XInput 2 is missing; the trigger keys are unavailable")
            return false
        }
        let accepted = version.pointee.major_version > 2 || (version.pointee.major_version == 2 && version.pointee.minor_version >= 2)
        free(version)
        guard accepted else {
            xcb_disconnect(connection)
            log("XInput 2.2 is missing; the trigger keys are unavailable")
            return false
        }
        self.connection = connection
        root = screen.pointee.root
        select(device: Self.deviceAll, mask: Self.hierarchyMask)
        let source = DispatchSource.makeReadSource(fileDescriptor: xcb_get_file_descriptor(connection), queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.drainEvents() }
        }
        source.resume()
        readSource = source
        isAvailable = true
        return true
    }

    /// Makes the grabs match `trigger`. A key trigger gets grabs; other triggers have none (modifier-only triggers
    /// follow in the raw-event slice).
    public func configure(_ trigger: GestureTrigger) {
        // Actions of another trigger wait for other modifiers.
        if trigger != self.trigger { dropActions() }
        self.trigger = trigger
        applyGrabs()
    }

    /// Releases every grab while a pause is active (issue #282): the trigger key then reaches the apps again. Actions
    /// that wait are dropped; the gesture of a stroke that was under way when the page became blocked comes after
    /// this and still runs.
    public func suspend() {
        isSuspended = true
        dropActions()
        releaseGrabs()
        updateRawSelection()
    }

    public func resume() {
        isSuspended = false
        applyGrabs()
    }

    /// Runs `action` once the trigger's modifiers are up, after the actions that already wait. Runs at once if no
    /// modifier is held. A key release of the
    /// trigger re-checks the modifiers; releases of the modifiers themselves follow in the raw-event slice.
    public func waitForRelease(of modifiers: PointerModifiers, then action: @escaping @MainActor () -> Void) {
        guard isAvailable else {
            action()
            return
        }
        releases.wait(for: modifiers, held: heldModifiers(), then: action)
        // While suspended the raw events are off until something waits.
        updateRawSelection()
    }

    /// Nothing waits any more.
    func dropActions() {
        releases.drop()
        updateRawSelection()
    }

    public func stop() {
        releaseGrabs()
        if rawSelected, let connection {
            select(device: Self.deviceAllMaster, mask: 0)
            rawSelected = false
            xcb_flush(connection)
        }
        readSource?.cancel()
        readSource = nil
        if let connection {
            xcb_disconnect(connection)
        }
        connection = nil
        isAvailable = false
        releases.drop()
    }

    // MARK: Grabs

    private func applyGrabs() {
        releaseGrabs()
        updateRawSelection()
        guard isAvailable, !isSuspended, case .key(let key) = trigger.input else { return }
        let variants = LinuxTriggerMapping.grabModifierVariants(for: trigger.modifiers)
        let detail = LinuxTriggerMapping.xKeycode(forEvdev: key.code)
        var placed = 0
        var refused = false
        for keyboard in slaveKeyboards() {
            if grab(device: keyboard.id, detail: detail, variants: variants) {
                grabs.append(Grab(device: keyboard.id, detail: detail, modifiers: variants))
                placed += 1
            } else {
                refused = true
            }
        }
        log("trigger key grab placed on \(placed) keyboards")
        if refused { onUnavailable() }
    }

    private func grab(device: UInt16, detail: UInt32, variants: [UInt32]) -> Bool {
        guard let connection else { return false }
        var mask = Self.keyMask
        let cookie = xcb_input_xi_passive_grab_device(
            connection,
            0, // XCB_CURRENT_TIME
            root,
            0, // XCB_NONE: no cursor
            detail,
            device,
            UInt16(variants.count),
            1,
            Self.grabTypeKeycode,
            Self.grabModeAsync,
            Self.grabModeAsync,
            Self.ownerNoOwner,
            &mask,
            variants
        )
        guard let reply = xcb_input_xi_passive_grab_device_reply(connection, cookie, nil) else {
            return false
        }
        defer { free(reply) }
        // The reply lists the modifier variants that could not be grabbed; none means the grab is in place.
        return reply.pointee.num_modifiers == 0
    }

    private func releaseGrabs() {
        guard let connection else {
            grabs.removeAll()
            return
        }
        for grab in grabs {
            xcb_input_xi_passive_ungrab_device(
                connection, root, grab.detail, grab.device, UInt16(grab.modifiers.count), Self.grabTypeKeycode, grab.modifiers
            )
        }
        grabs.removeAll()
        xcb_flush(connection)
    }

    /// The physical slave keyboards: their device ids and names. Our own and the XTEST keyboard are left out.
    private func slaveKeyboards() -> [(id: UInt16, name: String)] {
        guard let connection else { return [] }
        let cookie = xcb_input_xi_query_device(connection, Self.deviceAll)
        guard let reply = xcb_input_xi_query_device_reply(connection, cookie, nil) else { return [] }
        defer { free(reply) }
        var keyboards: [(id: UInt16, name: String)] = []
        var iterator = xcb_input_xi_query_device_infos_iterator(reply)
        while iterator.rem > 0 {
            let device = iterator.data!
            if device.pointee.type == Self.slaveKeyboardType {
                let name = xcb_input_xi_device_info_name(device)
                let length = Int(xcb_input_xi_device_info_name_length(device))
                let text = name.map {
                    String(decoding: UnsafeRawBufferPointer(start: UnsafeRawPointer($0), count: length), as: UTF8.self)
                } ?? ""
                if text == VirtualDeviceIdentity.keyboardName {
                    ownKeyboardId = device.pointee.deviceid
                }
                if !Self.excludedKeyboardNames.contains(text) {
                    keyboards.append((id: device.pointee.deviceid, name: text))
                }
            }
            xcb_input_xi_device_info_next(&iterator)
        }
        return keyboards
    }

    private func select(device: UInt16, mask: UInt32) {
        guard let connection else { return }
        // One event mask: the device id with its length in one word, then the mask words.
        var words: [UInt32] = [UInt32(device) | (1 << 16), mask]
        words.withUnsafeMutableBytes { raw in
            let masks = raw.baseAddress!.assumingMemoryBound(to: xcb_input_event_mask_t.self)
            xcb_input_xi_select_events(connection, root, 1, masks)
        }
        xcb_flush(connection)
    }

    /// The modifiers held now, from one pointer query; `nil` if the query fails.
    private func heldModifiers() -> PointerModifiers? {
        guard let connection else { return nil }
        let cookie = xcb_query_pointer(connection, root)
        guard let reply = xcb_query_pointer_reply(connection, cookie, nil) else { return nil }
        defer { free(reply) }
        return LinuxTriggerMapping.pointerModifiers(xMask: reply.pointee.mask)
    }

    // MARK: Modifiers (issue #282)

    /// Raw key events are needed with modifiers in the trigger, while the source is not paused or an action still
    /// waits for them to come up.
    nonisolated static func needsRawKeys(
        isAvailable: Bool, isSuspended: Bool, hasModifiers: Bool, isWaiting: Bool
    ) -> Bool {
        isAvailable && hasModifiers && (!isSuspended || isWaiting)
    }

    /// Selects or drops the raw key events (`needsRawKeys`). Raw events carry no grab, so they are read from every
    /// master device.
    private func updateRawSelection() {
        let wanted = Self.needsRawKeys(
            isAvailable: isAvailable, isSuspended: isSuspended, hasModifiers: !trigger.modifiers.isEmpty,
            isWaiting: releases.isWaiting
        )
        if wanted, !rawSelected {
            loadModifierMap()
            heldMask = queryHeldMask()
            select(device: Self.deviceAllMaster, mask: Self.rawKeyMask)
            rawSelected = true
        } else if !wanted, rawSelected {
            select(device: Self.deviceAllMaster, mask: 0)
            rawSelected = false
            heldMask = 0
        }
    }

    /// Reads the modifier keys of the server's mapping: which keycodes carry Shift, Control, Mod1 and Mod4.
    private func loadModifierMap() {
        guard let connection else { return }
        let reply = xcb_get_modifier_mapping_reply(connection, xcb_get_modifier_mapping(connection), nil)
        guard let reply else { return }
        defer { free(reply) }
        let perModifier = Int(reply.pointee.keycodes_per_modifier)
        let keycodes = xcb_get_modifier_mapping_keycodes(reply)
        let count = Int(xcb_get_modifier_mapping_keycodes_length(reply))
        var bits: [UInt32: UInt16] = [:]
        for modifierIndex in Self.trackedModifierBits {
            for slot in 0..<perModifier {
                let index = modifierIndex * perModifier + slot
                guard index < count, let keycodes else { break }
                let keycode = UInt32(keycodes[index])
                if keycode != 0 {
                    bits[keycode] = UInt16(1 << modifierIndex)
                }
            }
        }
        modifierBits = bits
    }

    private var heldPointerModifiers: PointerModifiers {
        LinuxTriggerMapping.pointerModifiers(xMask: heldMask)
    }

    /// The X modifier mask held now, from one pointer query; 0 if the query fails.
    private func queryHeldMask() -> UInt16 {
        guard let connection else { return 0 }
        let cookie = xcb_query_pointer(connection, root)
        guard let reply = xcb_query_pointer_reply(connection, cookie, nil) else { return 0 }
        defer { free(reply) }
        return reply.pointee.mask
    }

    /// Tracks the modifier keys from the raw events. A modifier change reaches the trigger; a release re-checks a
    /// waiting action. For a modifier-only trigger, any other key press while exactly its modifiers are held cancels
    /// the stroke (`unidentifiedKeyCode`), so typing a shortcut never leaves a gesture running.
    private func handleRawKey(_ event: UnsafeMutablePointer<xcb_generic_event_t>, isPress: Bool) {
        let raw = UnsafeRawPointer(event).assumingMemoryBound(to: xcb_input_raw_key_press_event_t.self).pointee
        guard raw.sourceid != ownKeyboardId else { return }
        let before = heldMask
        if let bit = modifierBits[raw.detail] {
            if isPress {
                heldMask |= bit
            } else {
                heldMask &= ~bit
            }
            // While suspended the keys are only followed for a waiting action.
            if heldMask != before, !isSuspended {
                onInput(.modifiersChanged(heldPointerModifiers))
            }
            if !isPress, releases.isWaiting {
                releases.modifiersChanged(held: heldPointerModifiers)
                updateRawSelection()
            }
        } else if isPress, !isSuspended, case .modifiers = trigger.input,
                  heldMask == LinuxTriggerMapping.xMask(for: trigger.modifiers) {
            onInput(.keyDown(code: TriggerKeyInput.unidentifiedKeyCode, modifiers: heldPointerModifiers, isRepeat: false))
        }
    }

    // MARK: Events

    /// Reads every pending event. Runs on the main queue when the connection's descriptor is readable.
    private func drainEvents() {
        guard let connection else { return }
        while let event = xcb_poll_for_event(connection) {
            defer { free(event) }
            if event.pointee.response_type & 0x7f == Self.mappingNotifyResponse {
                loadModifierMap()
                continue
            }
            guard event.pointee.response_type & 0x7f == Self.genericResponse else { continue }
            let generic = UnsafeRawPointer(event).assumingMemoryBound(to: xcb_ge_generic_event_t.self).pointee
            switch generic.event_type {
            case Self.keyPressType, Self.keyReleaseType:
                handleKey(event, isPress: generic.event_type == Self.keyPressType)
            case Self.rawKeyPressType, Self.rawKeyReleaseType:
                handleRawKey(event, isPress: generic.event_type == Self.rawKeyPressType)
            case Self.hierarchyType:
                // A keyboard was plugged or removed: the grabs are placed again on the current devices.
                applyGrabs()
            default:
                break
            }
        }
    }

    private func handleKey(_ event: UnsafeMutablePointer<xcb_generic_event_t>, isPress: Bool) {
        let key = UnsafeRawPointer(event).assumingMemoryBound(to: xcb_input_key_press_event_t.self).pointee
        let code = LinuxTriggerMapping.evdevKeyCode(forXKeycode: key.detail) ?? TriggerKeyInput.unidentifiedKeyCode
        if isPress {
            let modifiers = LinuxTriggerMapping.pointerModifiers(xMask: UInt16(truncatingIfNeeded: key.mods.effective))
            onInput(.keyDown(code: code, modifiers: modifiers, isRepeat: key.flags & Self.keyRepeatFlag != 0))
        } else {
            onInput(.keyUp(code: code))
            if releases.isWaiting {
                releases.modifiersChanged(held: rawSelected ? heldPointerModifiers : heldModifiers())
                updateRawSelection()
            }
        }
    }
}
#endif
