#if os(Linux)
import CXCB
import Foundation
import Glibc
import GestoLinuxKit

/// Follows the active window and the keyboard layout of an X11 session (issues #169, #170).
///
/// Event-driven: the root window's `PropertyNotify` for `_NET_ACTIVE_WINDOW` and `_XKB_RULES_NAMES`
/// wakes a `DispatchSource` on the xcb connection's descriptor. No polling, no timer. The app identifier
/// is the class of the active window's `WM_CLASS`.
@MainActor
public final class X11DesktopObserver: ActiveAppSource {
    public internal(set) var currentAppIdentifier: String?
    /// First layout of `_XKB_RULES_NAMES`, `nil` if unknown.
    public private(set) var keyboardLayoutName: String?
    /// All layouts of `_XKB_RULES_NAMES`; empty if unknown (issue #230).
    public private(set) var keyboardLayoutNames: [String] = []
    /// Variant of the first layout (`_XKB_RULES_NAMES`, fourth field), `""` if it has none, `nil` if unknown (issue #230).
    public private(set) var keyboardVariantName: String?
    public var onKeyboardLayoutChange: (@MainActor (String?) -> Void)?
    /// The active window with its X11 id (issue #230); `nil` if there is none.
    public private(set) var activeWindow: ActiveWindow?
    /// Fires when the active window changes, even to another window of the same app (`onChange` only fires when
    /// the app identifier changes). Not called for the initial value or when no window is active.
    public var onActiveWindowChange: (@MainActor (ActiveWindow) -> Void)?
    /// `--print-active-app`: logs the identifier and base64 WM_CLASS bytes on every change.
    public var dumpsWMClass = false

    private let log: @Sendable (String) -> Void
    private var connection: OpaquePointer?
    private var root: xcb_window_t = 0
    private var activeWindowAtom: xcb_atom_t = 0
    private var rulesNamesAtom: xcb_atom_t = 0
    private var windowTypeAtom: xcb_atom_t = 0
    private var normalWindowTypeAtom: xcb_atom_t = 0
    private var source: MainQueueReadSource?
    var onChange: (@MainActor (String?) -> Void)?
    private var reportedConnectionLoss = false
    /// `true` while one deferred `drain()` is waiting on the main actor (see `readActiveWindowNow`).
    private var drainScheduled = false
    /// Called once when the X server connection breaks: the X session is over (logout or a crashed
    /// server). The observer has stopped by then; the app active at that moment is reported as `nil` first.
    public var onConnectionLost: (@MainActor () -> Void)?

    public init(log: @escaping @Sendable (String) -> Void) {
        self.log = log
    }

    public func start(onChange: @escaping @MainActor (String?) -> Void) -> Bool {
        if connection != nil { return true }
        reportedConnectionLoss = false
        var screenNumber: Int32 = 0
        guard let connection = xcb_connect(nil, &screenNumber) else { return false }
        guard xcb_connection_has_error(connection) == 0 else {
            xcb_disconnect(connection)
            log("cannot connect to the X server; using the global gestures")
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
            log("the X server reported no screen; using the global gestures")
            return false
        }
        self.connection = connection
        root = screen.pointee.root
        activeWindowAtom = internAtom("_NET_ACTIVE_WINDOW")
        rulesNamesAtom = internAtom("_XKB_RULES_NAMES")
        windowTypeAtom = internAtom("_NET_WM_WINDOW_TYPE")
        normalWindowTypeAtom = internAtom("_NET_WM_WINDOW_TYPE_NORMAL")

        var mask: [UInt32] = [UInt32(XCB_EVENT_MASK_PROPERTY_CHANGE.rawValue)]
        _ = xcb_change_window_attributes(connection, root, UInt32(XCB_CW_EVENT_MASK.rawValue), &mask)
        _ = xcb_flush(connection)

        self.onChange = onChange
        readLayout()
        activeWindow = readActiveWindow()
        currentAppIdentifier = activeWindow?.appIdentifier
        if dumpsWMClass { log("active app: \(currentAppIdentifier ?? "none")") }
        onChange(currentAppIdentifier)

        source = MainQueueReadSource(
            fileDescriptor: xcb_get_file_descriptor(connection),
            onReadable: { [weak self] in self?.drain() },
            // The connection owns the descriptor: it is disconnected once the source is cancelled.
            onCancelled: { xcb_disconnect(connection) }
        )
        // Replies above may have queued events without making the descriptor readable again.
        drain()
        return true
    }

    public func stop() {
        source?.cancel()
        source = nil
        connection = nil
        onChange = nil
    }

    // MARK: Events

    private func drain() {
        guard let connection else { return }
        while let event = xcb_poll_for_event(connection) {
            defer { free(event) }
            guard Int32(event.pointee.response_type & 0x7f) == XCB_PROPERTY_NOTIFY else { continue }
            let notify = UnsafeRawPointer(event).assumingMemoryBound(to: xcb_property_notify_event_t.self).pointee
            guard notify.window == root else { continue }
            if notify.atom == activeWindowAtom {
                let window = readActiveWindow()
                let identifier = window?.appIdentifier
                if window?.id != activeWindow?.id {
                    activeWindow = window
                    if let window { onActiveWindowChange?(window) }
                }
                if identifier != currentAppIdentifier {
                    currentAppIdentifier = identifier
                    if dumpsWMClass { log("active app: \(identifier ?? "none")") }
                    onChange?(identifier)
                }
            } else if notify.atom == rulesNamesAtom {
                readLayout()
            }
        }
        if xcb_connection_has_error(connection) != 0 {
            handleConnectionLoss()
        }
    }

    func handleConnectionLoss() {
        guard !reportedConnectionLoss else { return }
        reportedConnectionLoss = true
        log("lost the X server connection")
        let callback = onChange
        stop()
        activeWindow = nil
        if currentAppIdentifier != nil {
            currentAppIdentifier = nil
            callback?(nil)
        }
        onConnectionLost?()
    }

    // MARK: Properties

    private func internAtom(_ name: String) -> xcb_atom_t {
        guard let connection else { return 0 }
        let cookie = name.withCString { xcb_intern_atom(connection, 0, UInt16(strlen($0)), $0) }
        guard let reply = xcb_intern_atom_reply(connection, cookie, nil) else { return 0 }
        defer { free(reply) }
        return reply.pointee.atom
    }

    /// Bytes of `property` on `window`, `nil` if missing or on error.
    private func propertyBytes(_ window: xcb_window_t, _ property: xcb_atom_t, type: xcb_atom_t, longLength: UInt32) -> [UInt8]? {
        guard let connection, property != 0 else { return nil }
        let cookie = xcb_get_property(connection, 0, window, property, type, 0, longLength)
        guard let reply = xcb_get_property_reply(connection, cookie, nil) else { return nil }
        defer { free(reply) }
        let length = Int(xcb_get_property_value_length(reply))
        guard length > 0, let value = xcb_get_property_value(reply) else { return nil }
        return [UInt8](UnsafeRawBufferPointer(start: value, count: length))
    }

    /// One round trip to the X server for the active window now: the id of `_NET_ACTIVE_WINDOW` and the `WM_CLASS`
    /// identifier of that window, plus whether it is a normal window (`WM_TRANSIENT_FOR` and `_NET_WM_WINDOW_TYPE`).
    /// `nil` without a connection or without an active window (issue #230). Only this read pays for the extra
    /// requests: the search menu coordinator uses it right before typing and applies `FilesWindowRule` to the result.
    public func readActiveWindowNow() -> ActiveWindow? {
        guard connection != nil else { return nil }
        let window = readActiveWindow(checkingWindowKind: true)
        scheduleDrain()
        return window
    }

    /// The round trip above can make xcb move a `_NET_ACTIVE_WINDOW` PropertyNotify that arrives meanwhile into its
    /// own queue without the descriptor becoming readable again (as in `start()`), so the change would stay unseen
    /// until the next X event. One drain on the main actor picks it up. It is never inline: the caller is the search
    /// menu coordinator in the middle of a state change, and a drain calls back into it. At most one is pending.
    private func scheduleDrain() {
        guard !drainScheduled else { return }
        drainScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.drainScheduled = false
            self.drain()
        }
    }

    /// `true` if any modifier but Caps Lock and Num Lock is held right now (issue #230): Shift, Control, Alt (Mod1),
    /// Super (Mod4), AltGr (usually Mod5) and the rarer Mod3 (`LinuxModifierMask`). Without a connection, or if the
    /// query fails, the answer is `true`: unknown fails closed. The round trip can pull a `PropertyNotify` into
    /// xcb's queue without waking the descriptor, so one drain is scheduled afterwards (see `scheduleDrain`).
    public func modifierKeysHeld() -> Bool {
        guard let connection else { return true }
        let cookie = xcb_query_pointer(connection, root)
        let reply = xcb_query_pointer_reply(connection, cookie, nil)
        scheduleDrain()
        guard let reply else { return true }
        defer { free(reply) }
        return LinuxModifierMask.blocksTyping(reply.pointee.mask)
    }

    /// `checkingWindowKind` adds two requests for `isNormal`; without it `isNormal` keeps its default `true`. Windows
    /// reported through `PropertyNotify` (`drain()`) skip it so a window change costs no extra round trips: the
    /// search menu re-reads the window with the check before it types (`readActiveWindowNow`).
    private func readActiveWindow(checkingWindowKind: Bool = false) -> ActiveWindow? {
        guard let windowBytes = propertyBytes(root, activeWindowAtom, type: xcb_atom_t(XCB_ATOM_WINDOW.rawValue), longLength: 1),
              windowBytes.count >= 4 else { return nil }
        let window = windowBytes.withUnsafeBytes { $0.loadUnaligned(as: xcb_window_t.self) }
        guard window != 0 else { return nil }
        let isNormal = checkingWindowKind ? isNormalWindow(window) : true
        guard let classBytes = propertyBytes(window, xcb_atom_t(XCB_ATOM_WM_CLASS.rawValue),
                                             type: xcb_atom_t(XCB_ATOM_STRING.rawValue), longLength: 256)
        else { return ActiveWindow(id: window, appIdentifier: nil, isNormal: isNormal) }
        let identifier = WMClass.appIdentifier(fromProperty: classBytes)
        if dumpsWMClass {
            log("WM_CLASS base64 \(Data(classBytes).base64EncodedString())")
        }
        return ActiveWindow(id: window, appIdentifier: identifier, isNormal: isNormal)
    }

    /// Reads `WM_TRANSIENT_FOR` and `_NET_WM_WINDOW_TYPE` of `window` (issue #230). A window whose type atom could
    /// not be interned counts as having no type.
    private func isNormalWindow(_ window: xcb_window_t) -> Bool {
        let transient = propertyBytes(window, xcb_atom_t(XCB_ATOM_WM_TRANSIENT_FOR.rawValue),
                                      type: xcb_atom_t(XCB_ATOM_WINDOW.rawValue), longLength: 1) != nil
        let typeBytes = propertyBytes(window, windowTypeAtom, type: xcb_atom_t(XCB_ATOM_ATOM.rawValue), longLength: 32) ?? []
        let types = typeBytes.withUnsafeBytes { raw in
            (0..<(raw.count / 4)).map { raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) }
        }
        return ActiveWindow.isNormalWindow(hasTransientFor: transient, windowTypes: types, normalType: normalWindowTypeAtom)
    }

    private func readLayout() {
        let bytes = propertyBytes(root, rulesNamesAtom, type: xcb_atom_t(XCB_ATOM_STRING.rawValue), longLength: 1024)
        let name = bytes.flatMap { XKBLayoutNames.layouts(fromRulesNames: $0).first }
        let names = bytes.map { XKBLayoutNames.layouts(fromRulesNames: $0) } ?? []
        let variant = bytes.map { XKBLayoutNames.firstVariant(fromRulesNames: $0) }
        // A changed variant matters for typed text (issue #230), so it reports too.
        guard name != keyboardLayoutName || variant != keyboardVariantName || names != keyboardLayoutNames else { return }
        keyboardLayoutNames = names
        keyboardLayoutName = name
        keyboardVariantName = variant
        onKeyboardLayoutChange?(name)
    }
}
#endif
