#if os(Linux)
import Glibc
import GestoCore

/// Asks at a mouse press whether exactly the modifiers of a button trigger are held (issue #282).
protocol ModifierProbe {
    /// `nil`: unknown, which lets the press pass through (fail open).
    func matches(_ wanted: PointerModifiers) -> Bool?
    func close()
}

/// Where the reader asks. Fixed per session, part of `ReaderLoopConfiguration`: the reader never guesses from
/// `DISPLAY`, which XWayland sets as well.
public enum ModifierProbeKind: Sendable {
    case none
    case x11
    /// Over the second connection of the GNOME Shell extension.
    case shell
}

/// The reader's side of the modifier question: it keeps the duplicate of the extension's connection, also while the
/// trigger needs no modifiers, and opens a probe only when it does. Not `Sendable`: it lives on the reader thread.
struct ModifierProbeSlot {
    private let kind: ModifierProbeKind
    private let connectX11: () -> (any ModifierProbe)?
    private let shellTimeout: Int
    /// Owned here, closed on replace and on `close`.
    private var shellDescriptor: Int32?
    private var needsModifiers = false
    private(set) var probe: (any ModifierProbe)?

    init(
        kind: ModifierProbeKind, shellDescriptor: Int32?,
        shellTimeout: Int = ShellModifierProbe.timeoutMilliseconds,
        connectX11: @escaping () -> (any ModifierProbe)? = { X11ModifierProbe.connect() }
    ) {
        self.kind = kind
        self.shellTimeout = shellTimeout
        self.shellDescriptor = shellDescriptor
        self.connectX11 = connectX11
    }

    /// A button trigger with modifiers asks; every other trigger does not.
    mutating func follow(_ trigger: GestureTrigger) {
        needsModifiers = trigger.button != nil && trigger.requiredModifiers != nil
        openIfNeeded()
    }

    /// Takes ownership of `descriptor`.
    mutating func replaceShellDescriptor(_ descriptor: Int32?) {
        closeProbe()
        closeDescriptor()
        shellDescriptor = descriptor
        openIfNeeded()
    }

    mutating func close() {
        needsModifiers = false
        closeProbe()
        closeDescriptor()
    }

    private mutating func openIfNeeded() {
        guard needsModifiers else {
            closeProbe()
            return
        }
        guard probe == nil else { return }
        switch kind {
        case .none: break
        case .x11: probe = connectX11()
        case .shell:
            probe = shellDescriptor.map { ShellModifierProbe(descriptor: $0, timeoutMilliseconds: shellTimeout) }
        }
    }

    private mutating func closeProbe() {
        probe?.close()
        probe = nil
    }

    private mutating func closeDescriptor() {
        if let shellDescriptor { _ = Glibc.close(shellDescriptor) }
        shellDescriptor = nil
    }
}
#endif
