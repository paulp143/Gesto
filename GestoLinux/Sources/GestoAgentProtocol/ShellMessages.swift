/// Which of its two connections the extension opened.
public enum ShellRole: String, Sendable {
    /// The connection every message runs over.
    case main
    /// The second connection, for the modifier queries of the input reader.
    case probe
}

/// The focused window as the extension reports it. There is deliberately no window title.
public struct ShellWindow: Equatable, Sendable {
    /// `Meta.Window.get_stable_sequence()`, never 0.
    public let id: UInt32
    public let isNormal: Bool
    public let wmClass: String
    public let instance: String
    public let sandboxAppID: String
    public let gtkAppID: String

    public init(id: UInt32, isNormal: Bool, wmClass: String, instance: String, sandboxAppID: String, gtkAppID: String) {
        self.id = id
        self.isNormal = isNormal
        self.wmClass = wmClass
        self.instance = instance
        self.sandboxAppID = sandboxAppID
        self.gtkAppID = gtkAppID
    }
}

/// The text the user had selected, or something that contains it such as a search address. It has no textual form,
/// so a message that is logged by accident does not carry it along; only `text` reads it.
public struct PrivateText: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var description: String { "<private>" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: []) }
}

/// Which trigger keys the extension has to watch. The modifiers are a `PointerModifiers` raw value.
public enum ShellTriggerWatch: Equatable, Sendable {
    case off
    /// A key alone, by its evdev code.
    case key(code: UInt16, mask: Int)
    /// Modifiers alone.
    case modifiers(mask: Int)
}

/// Messages from the GNOME Shell extension to the daemon.
public enum ShellToDaemon: Sendable, Equatable {
    /// The first line of a connection.
    case hello(protocolVersion: Int, role: ShellRole, extensionVersion: String, shellVersion: String)
    case focus(ShellWindow)
    case focusNone
    /// The active input source.
    case layout(name: String, variant: String)
    /// The answer to `modifiersQuery`.
    case modifiersMatch(id: Int, matches: Bool)
    /// The answer to `modifiersWait`.
    case modifiersReleased(id: Int)
    case triggerDown
    case triggerUp
    /// The watched key could not be bound.
    case triggerUnavailable
    case selection(id: Int, text: PrivateText)
    case selectionNone(id: Int)
    case searchMenuChoose(id: Int, row: Int)
    case searchMenuClosed(id: Int)
    case uriLaunchFailed
    case functionMenuChoose(menuID: Int, row: Int)
    case filesLaunchFailed
}

/// Messages from the daemon to the GNOME Shell extension.
public enum DaemonToShell: Sendable, Equatable {
    case welcome(protocolVersion: Int)
    case reject(protocolVersion: Int)
    /// Are exactly these modifiers held? A mask of 0 asks whether none is held.
    case modifiersQuery(id: Int, mask: Int)
    /// Answer once these modifiers are up.
    case modifiersWait(id: Int, mask: Int)
    case modifiersWaitCancel(id: Int)
    case triggerWatch(ShellTriggerWatch)
    /// Play the watched key as a normal press.
    case triggerReplay
    case selectionRead(id: Int)
    case searchMenuShow(id: Int, titles: [String])
    case searchMenuHide
    case openURI(PrivateText)
    /// A drawing or menu message, written exactly like for the agent. Messages that belong to the agent alone
    /// cannot be sent (`ShellWireFormat.encode` returns `nil`).
    case overlay(DaemonToAgent)
}
