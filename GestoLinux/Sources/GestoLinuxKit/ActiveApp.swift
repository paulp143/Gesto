import GestoCore

/// Platform seam for the frontmost app on Linux (issue #169). Backends: X11 now, KDE/wlroots later.
@MainActor
public protocol ActiveAppSource: AnyObject {
    /// App identifier (WM_CLASS class), `nil` if unknown. Matched case-insensitively by the catalog.
    var currentAppIdentifier: String? { get }
    /// Starts observing; `onChange` fires once with the initial value and then only on actual changes.
    /// `false` if unavailable.
    func start(onChange: @escaping @MainActor (String?) -> Void) -> Bool
    /// Idempotent.
    func stop()
}

/// The X11 `WM_CLASS` property of a window.
public enum WMClass {
    /// WM_CLASS bytes "instance\0class\0" → class, else instance. Trimmed; `nil` if empty or not valid UTF-8.
    public static func appIdentifier(fromProperty bytes: [UInt8]) -> String? {
        let fields = bytes.split(separator: 0, omittingEmptySubsequences: true)
        for field in [fields.dropFirst().first, fields.first] {
            guard let field else { continue }
            let text = String(decoding: field, as: UTF8.self)
            // Invalid sequences decode to U+FFFD, so the round trip differs from the input.
            guard Array(text.utf8) == Array(field) else { return nil }
            let trimmed = String(text.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }
}

/// The kind of graphical session Gesto runs in.
public enum LinuxSession: Equatable, Sendable {
    case x11, wayland, gnomeWayland, unknown

    /// XDG_SESSION_TYPE ("x11"/"wayland", case-insensitive), else WAYLAND_DISPLAY set → wayland,
    /// else DISPLAY set → x11, else unknown. A Wayland session whose XDG_CURRENT_DESKTOP lists GNOME is
    /// `gnomeWayland`.
    public init(environment: [String: String]) {
        switch environment["XDG_SESSION_TYPE"]?.lowercased() {
        case "x11": self = .x11
        case "wayland": self = .wayland
        default:
            if let wayland = environment["WAYLAND_DISPLAY"], !wayland.isEmpty {
                self = .wayland
            } else if let display = environment["DISPLAY"], !display.isEmpty {
                self = .x11
            } else {
                self = .unknown
            }
        }
        if case .wayland = self, Self.listsGnome(environment["XDG_CURRENT_DESKTOP"]) {
            self = .gnomeWayland
        }
    }

    public var isWayland: Bool {
        switch self {
        case .wayland, .gnomeWayland: true
        case .x11, .unknown: false
        }
    }

    /// Wayland compositors keep the active window private; only GNOME's tells it, through Gesto's extension.
    public var supportsActiveApp: Bool { self == .x11 || self == .gnomeWayland }
    /// Only X11 lets a client position an unmanaged overlay window.
    public var supportsOverlay: Bool { self == .x11 }

    /// `desktop` is XDG_CURRENT_DESKTOP, a list separated by colons.
    private static func listsGnome(_ desktop: String?) -> Bool {
        (desktop ?? "").split(separator: ":").contains { $0.lowercased() == "gnome" }
    }
}

public enum LinuxAppIdentity {
    /// WM_CLASS of the settings window; the help bar hides for it.
    public static let settingsAppIdentifier = "gesto-settings"
}

/// The active window: its X11 id and the app identifier of its `WM_CLASS` (issue #230). The id tells two windows of
/// the same app apart, which the identifier alone cannot.
public struct ActiveWindow: Equatable, Sendable {
    public let id: UInt32
    public let appIdentifier: String?
    /// `true` for a normal top-level window, `false` for a dialog, popup or other special window
    /// (`isNormalWindow`). Only a normal window counts as the Files window.
    public let isNormal: Bool

    public init(id: UInt32, appIdentifier: String?, isNormal: Bool = true) {
        self.id = id
        self.appIdentifier = appIdentifier
        self.isNormal = isNormal
    }

    /// Decodes the bytes of an atom list property such as `_NET_WM_WINDOW_TYPE` into atoms. X delivers format-32
    /// values in the byte order of the host that reads them; this decoder assumes a little-endian host, which holds
    /// for the amd64 machines Gesto supports (and for arm64 Linux, where the tests run).
    /// A trailing partial word is ignored.
    public static func atoms(fromPropertyBytes bytes: [UInt8]) -> [UInt32] {
        (0..<(bytes.count / 4)).map { index in
            let base = index * 4
            return UInt32(bytes[base]) | UInt32(bytes[base + 1]) << 8
                | UInt32(bytes[base + 2]) << 16 | UInt32(bytes[base + 3]) << 24
        }
    }

    /// A window is normal if it is not transient for another window and its `_NET_WM_WINDOW_TYPE` is missing or lists
    /// `_NET_WM_WINDOW_TYPE_NORMAL`. A Nautilus dialog (a transient window) must not be taken for the Files window.
    public static func isNormalWindow(hasTransientFor: Bool, windowTypes: [UInt32], normalType: UInt32) -> Bool {
        guard !hasTransientFor else { return false }
        return windowTypes.isEmpty || windowTypes.contains(normalType)
    }
}

/// While a dialog of the settings window is in front, the trigger belongs to the dialog (issue #343): the gesture
/// is drawn there with any mouse button, and nothing may be performed. The main window of the settings keeps
/// its gestures.
public enum SettingsDialogRule {
    /// `true` for the settings window and its dialogs; compared without regard to case, like the profiles.
    public static func isSettingsApp(_ identifier: String?) -> Bool {
        identifier?.lowercased() == LinuxAppIdentity.settingsAppIdentifier
    }

    /// `true` only for a dialog of the settings, which is not a normal window.
    public static func blocksGestures(_ window: ActiveWindow?) -> Bool {
        guard let window else { return false }
        return isSettingsApp(window.appIdentifier) && !window.isNormal
    }
}

/// Which window counts as the Files window that the search menu opened (issue #230).
public enum FilesWindowRule {
    /// The `WM_CLASS` class of Nautilus (`org.gnome.Nautilus`), matched case-insensitively like the profiles.
    public static let appIdentifier = "org.gnome.nautilus"

    /// `true` for a normal Nautilus window that is not the window the menu was opened from: the text is only typed into
    /// a window that is both active and new. A window without an id never counts, nor does a dialog.
    public static func accepts(_ window: ActiveWindow, source: UInt32) -> Bool {
        window.id != 0 && window.id != source && window.isNormal && window.appIdentifier?.lowercased() == appIdentifier
    }
}

/// The X11 modifier mask of a pointer query (issue #230).
public enum LinuxModifierMask {
    /// Lock (Caps Lock) and Mod2 (Num Lock) do not change what a typed key means.
    private static let ignored: UInt16 = 0x02 | 0x10
    /// The eight modifier bits; the bits above are mouse buttons.
    private static let modifierBits: UInt16 = 0xFF

    /// `true` if any modifier but Caps Lock and Num Lock is set: Shift, Control, Mod1 (Alt), Mod3, Mod4 (Super) or
    /// Mod5 (usually AltGr). Typing would then produce other characters or shortcuts. Mouse button bits do not count.
    public static func blocksTyping(_ mask: UInt16) -> Bool {
        mask & modifierBits & ~ignored != 0
    }
}
