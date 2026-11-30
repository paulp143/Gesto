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
    public var onKeyboardLayoutChange: (@MainActor (String?) -> Void)?
    /// `--print-active-app`: logs the identifier and base64 WM_CLASS bytes on every change.
    public var dumpsWMClass = false

    private let log: @Sendable (String) -> Void
    private var connection: OpaquePointer?
    private var root: xcb_window_t = 0
    private var activeWindowAtom: xcb_atom_t = 0
    private var rulesNamesAtom: xcb_atom_t = 0
    private var source: MainQueueReadSource?
    var onChange: (@MainActor (String?) -> Void)?
    private var reportedConnectionLoss = false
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

        var mask: [UInt32] = [UInt32(XCB_EVENT_MASK_PROPERTY_CHANGE.rawValue)]
        _ = xcb_change_window_attributes(connection, root, UInt32(XCB_CW_EVENT_MASK.rawValue), &mask)
        _ = xcb_flush(connection)

        self.onChange = onChange
        readLayout()
        currentAppIdentifier = readActiveApp()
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
                let identifier = readActiveApp()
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

    private func readActiveApp() -> String? {
        guard let windowBytes = propertyBytes(root, activeWindowAtom, type: xcb_atom_t(XCB_ATOM_WINDOW.rawValue), longLength: 1),
              windowBytes.count >= 4 else { return nil }
        let window = windowBytes.withUnsafeBytes { $0.loadUnaligned(as: xcb_window_t.self) }
        guard window != 0,
              let classBytes = propertyBytes(window, xcb_atom_t(XCB_ATOM_WM_CLASS.rawValue),
                                             type: xcb_atom_t(XCB_ATOM_STRING.rawValue), longLength: 256)
        else { return nil }
        let identifier = WMClass.appIdentifier(fromProperty: classBytes)
        if dumpsWMClass {
            log("WM_CLASS base64 \(Data(classBytes).base64EncodedString())")
        }
        return identifier
    }

    private func readLayout() {
        let bytes = propertyBytes(root, rulesNamesAtom, type: xcb_atom_t(XCB_ATOM_STRING.rawValue), longLength: 1024)
        let name = bytes.flatMap { XKBLayoutNames.layouts(fromRulesNames: $0).first }
        guard name != keyboardLayoutName else { return }
        keyboardLayoutName = name
        onKeyboardLayoutChange?(name)
    }
}
#endif
