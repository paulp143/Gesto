#if os(Linux)
import CXCB
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit

/// Reads the modifier keys held at a mouse press over X11 (issue #282): one `xcb_query_pointer` on the reader
/// thread, only for a button trigger with modifiers. It owns its own connection. Not `Sendable`: it is created
/// and used only inside `EvdevReaderLoop`.
final class X11ModifierProbe: ModifierProbe {
    /// `xcb_connection_t` is an incomplete struct, which Swift imports as `OpaquePointer`.
    private let connection: OpaquePointer
    private let root: xcb_window_t
    private var isClosed = false

    private init(connection: OpaquePointer, root: xcb_window_t) {
        self.connection = connection
        self.root = root
    }

    /// A probe on the X server of `DISPLAY`, or `nil` without a display or on any error.
    static func connect() -> X11ModifierProbe? {
        var screenNumber: Int32 = 0
        guard let connection = xcb_connect(nil, &screenNumber) else { return nil }
        guard xcb_connection_has_error(connection) == 0 else {
            xcb_disconnect(connection)
            return nil
        }
        var screens = xcb_setup_roots_iterator(xcb_get_setup(connection))
        var index: Int32 = 0
        while index < screenNumber, screens.rem > 0 {
            xcb_screen_next(&screens)
            index += 1
        }
        guard screens.rem > 0, let screen = screens.data else {
            xcb_disconnect(connection)
            return nil
        }
        return X11ModifierProbe(connection: connection, root: screen.pointee.root)
    }

    func matches(_ wanted: PointerModifiers) -> Bool? {
        currentModifiers().map { $0 == wanted }
    }

    /// The modifiers held now, or `nil` if the query fails. `nil` lets the press pass through (fail open).
    private func currentModifiers() -> PointerModifiers? {
        let cookie = xcb_query_pointer(connection, root)
        guard let reply = xcb_query_pointer_reply(connection, cookie, nil) else { return nil }
        defer { free(reply) }
        return LinuxTriggerMapping.pointerModifiers(xMask: reply.pointee.mask)
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        xcb_disconnect(connection)
    }

    deinit {
        close()
    }
}
#endif
