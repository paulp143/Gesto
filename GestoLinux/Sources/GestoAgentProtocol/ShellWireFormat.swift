/// The line protocol between the daemon and the GNOME Shell extension, protocol 1. Lines are built like the agent's
/// (`AgentWireFormat`: tab separated, escaped text fields, at most `maximumLineBytes`), and the drawing messages are
/// the agent's lines byte for byte. The JavaScript side is `GnomeExtension/lib/logic/wire.js`.
public enum ShellWireFormat {
    public static let protocolVersion = 1
    /// Longest selected text in UTF-8 bytes. Escaping at most doubles it, so it fits the line limit.
    public static let maximumSelectionBytes = 4096
    /// All `PointerModifiers` bits.
    private static let modifierMasks = 0...15
    /// evdev key codes of a keyboard (`KEY_MAX` is 0x2ff).
    private static let keyCodes = 1...767

    // MARK: Encoding

    /// One line with a trailing newline; `nil` for a message that never goes to the shell.
    public static func encode(_ message: DaemonToShell) -> String? {
        switch message {
        case .welcome(let version):
            return line(["shell-welcome", String(version)])
        case .reject(let version):
            return line(["shell-reject", String(version)])
        case .modifiersQuery(let id, let mask):
            return line(["modifiers-query", String(id), String(mask)])
        case .modifiersWait(let id, let mask):
            return line(["modifiers-wait", String(id), String(mask)])
        case .modifiersWaitCancel(let id):
            return line(["modifiers-wait-cancel", String(id)])
        case .triggerWatch(.off):
            return line(["trigger-watch", "none", "0", "0"])
        case .triggerWatch(.key(let code, let mask)):
            return line(["trigger-watch", "key", String(code), String(mask)])
        case .triggerWatch(.modifiers(let mask)):
            return line(["trigger-watch", "modifiers", "0", String(mask)])
        case .triggerReplay:
            return line(["trigger-replay"])
        case .selectionRead(let id):
            return line(["selection-read", String(id)])
        case .searchMenuShow(let id, let titles):
            return line(["search-menu-show", String(id)] + titles.map(AgentWireFormat.escaped))
        case .searchMenuHide:
            return line(["search-menu-hide"])
        case .openURI(let url):
            return line(["open-uri", AgentWireFormat.escaped(url.text)])
        case .overlay(let drawing):
            return goesToShell(drawing) ? AgentWireFormat.encode(drawing) : nil
        }
    }

    /// One line with a trailing newline.
    public static func encode(_ message: ShellToDaemon) -> String {
        switch message {
        case .hello(let version, let role, let extensionVersion, let shellVersion):
            line(["shell-hello", String(version), role.rawValue,
                  AgentWireFormat.escaped(extensionVersion), AgentWireFormat.escaped(shellVersion)])
        case .focus(let window):
            line(["focus", String(window.id), window.isNormal ? "1" : "0"]
                + [window.wmClass, window.instance, window.sandboxAppID, window.gtkAppID].map(AgentWireFormat.escaped))
        case .focusNone:
            line(["focus-none"])
        case .layout(let name, let variant):
            line(["layout", AgentWireFormat.escaped(name), AgentWireFormat.escaped(variant)])
        case .modifiersMatch(let id, let matches):
            line(["modifiers-match", String(id), matches ? "1" : "0"])
        case .modifiersReleased(let id):
            line(["modifiers-released", String(id)])
        case .triggerDown:
            line(["trigger-down"])
        case .triggerUp:
            line(["trigger-up"])
        case .triggerUnavailable:
            line(["trigger-unavailable"])
        case .selection(let id, let selected):
            line(["selection", String(id), AgentWireFormat.escaped(selected.text)])
        case .selectionNone(let id):
            line(["selection-none", String(id)])
        case .searchMenuChoose(let id, let row):
            line(["search-menu-choose", String(id), String(row)])
        case .searchMenuClosed(let id):
            line(["search-menu-closed", String(id)])
        case .uriLaunchFailed:
            line(["uri-launch-failed"])
        case .functionMenuChoose(let menuID, let row):
            AgentWireFormat.encode(AgentToDaemon.functionMenuChoose(id: menuID, index: row))
        case .filesLaunchFailed:
            AgentWireFormat.encode(AgentToDaemon.filesLaunchFailed)
        }
    }

    // MARK: Decoding

    /// `line` without its newline. `nil` for a line that is too long, an unknown kind, a wrong number of fields, a
    /// bad value or a bad escape: a damaged line is dropped, never guessed.
    public static func decodeShellMessage(_ line: Substring) -> ShellToDaemon? {
        guard line.utf8.count <= AgentWireFormat.maximumLineBytes else { return nil }
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard let kind = fields.first else { return nil }
        let arguments = Array(fields.dropFirst())
        switch (kind, arguments.count) {
        case ("shell-hello", 4):
            guard let version = number(arguments[0]), let role = ShellRole(rawValue: String(arguments[1])),
                  let extensionVersion = text(arguments[2]), let shellVersion = text(arguments[3]) else { return nil }
            return .hello(protocolVersion: version, role: role, extensionVersion: extensionVersion, shellVersion: shellVersion)
        case ("focus", 6):
            guard let id = number(arguments[0]).flatMap(UInt32.init(exactly:)), id != 0,
                  let isNormal = AgentWireFormat.flag(arguments[1]),
                  let wmClass = text(arguments[2]), let instance = text(arguments[3]),
                  let sandbox = text(arguments[4]), let gtk = text(arguments[5]) else { return nil }
            return .focus(ShellWindow(
                id: id, isNormal: isNormal, wmClass: wmClass, instance: instance, sandboxAppID: sandbox, gtkAppID: gtk
            ))
        case ("focus-none", 0):
            return .focusNone
        case ("layout", 2):
            guard let name = text(arguments[0]), let variant = text(arguments[1]) else { return nil }
            return .layout(name: name, variant: variant)
        case ("modifiers-match", 2):
            guard let id = number(arguments[0]), let matches = AgentWireFormat.flag(arguments[1]) else { return nil }
            return .modifiersMatch(id: id, matches: matches)
        case ("modifiers-released", 1):
            return number(arguments[0]).map { .modifiersReleased(id: $0) }
        case ("trigger-down", 0):
            return .triggerDown
        case ("trigger-up", 0):
            return .triggerUp
        case ("trigger-unavailable", 0):
            return .triggerUnavailable
        case ("selection", 2):
            guard let id = number(arguments[0]), let selected = text(arguments[1]),
                  !selected.isEmpty, selected.utf8.count <= maximumSelectionBytes else { return nil }
            return .selection(id: id, text: PrivateText(selected))
        case ("selection-none", 1):
            return number(arguments[0]).map { .selectionNone(id: $0) }
        case ("search-menu-choose", 2):
            guard let id = number(arguments[0]), let row = number(arguments[1]) else { return nil }
            return .searchMenuChoose(id: id, row: row)
        case ("search-menu-closed", 1):
            return number(arguments[0]).map { .searchMenuClosed(id: $0) }
        case ("uri-launch-failed", 0):
            return .uriLaunchFailed
        case ("function-menu-choose", _), ("files-launch-failed", _):
            switch AgentWireFormat.decodeAgentMessage(line) {
            case .functionMenuChoose(let menuID, let row): return .functionMenuChoose(menuID: menuID, row: row)
            case .filesLaunchFailed: return .filesLaunchFailed
            default: return nil
            }
        default:
            return nil
        }
    }

    /// `line` without its newline; same rules as `decodeShellMessage`.
    public static func decodeDaemonMessage(_ line: Substring) -> DaemonToShell? {
        guard line.utf8.count <= AgentWireFormat.maximumLineBytes else { return nil }
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard let kind = fields.first else { return nil }
        let arguments = Array(fields.dropFirst())
        switch (kind, arguments.count) {
        case ("shell-welcome", 1):
            return number(arguments[0]).map { .welcome(protocolVersion: $0) }
        case ("shell-reject", 1):
            return number(arguments[0]).map { .reject(protocolVersion: $0) }
        case ("modifiers-query", 2):
            guard let id = number(arguments[0]), let mask = mask(arguments[1]) else { return nil }
            return .modifiersQuery(id: id, mask: mask)
        case ("modifiers-wait", 2):
            guard let id = number(arguments[0]), let mask = mask(arguments[1]) else { return nil }
            return .modifiersWait(id: id, mask: mask)
        case ("modifiers-wait-cancel", 1):
            return number(arguments[0]).map { .modifiersWaitCancel(id: $0) }
        case ("trigger-watch", 3):
            return triggerWatch(arguments).map { .triggerWatch($0) }
        case ("trigger-replay", 0):
            return .triggerReplay
        case ("selection-read", 1):
            return number(arguments[0]).map { .selectionRead(id: $0) }
        case ("search-menu-show", 2...(SearchMenuItem.maximumCount + 1)):
            let titles = arguments.dropFirst().compactMap(text)
            guard let id = number(arguments[0]), titles.count == arguments.count - 1,
                  !titles.contains(where: \.isEmpty) else { return nil }
            return .searchMenuShow(id: id, titles: titles)
        case ("search-menu-hide", 0):
            return .searchMenuHide
        case ("open-uri", 1):
            guard let url = text(arguments[0]), !url.isEmpty else { return nil }
            return .openURI(PrivateText(url))
        default:
            guard let drawing = AgentWireFormat.decodeDaemonMessage(line), goesToShell(drawing) else { return nil }
            return .overlay(drawing)
        }
    }

    // MARK: Helpers

    /// Drawing and menu messages go to whoever draws; the rest belongs to the agent. The search menu has its own
    /// messages towards the shell.
    private static func goesToShell(_ message: DaemonToAgent) -> Bool {
        switch message {
        case .hudShow, .hudUpdate, .hudHide, .hudText, .helpBar, .helpBarHide, .strokeBegin, .trailPoint,
             .overlayStyle, .trailEffects, .launchFiles, .functionMenuOpen, .functionMenuClose:
            true
        case .tray, .problem, .updateSetting, .searchMenuOpen, .searchMenuClose, .pageWatch, .pageRecheck:
            false
        }
    }

    private static func triggerWatch(_ arguments: [Substring]) -> ShellTriggerWatch? {
        guard let code = number(arguments[1]), let mask = mask(arguments[2]) else { return nil }
        switch arguments[0] {
        case "none":
            return code == 0 && mask == 0 ? .off : nil
        case "key":
            return keyCodes.contains(code) ? .key(code: UInt16(code), mask: mask) : nil
        case "modifiers":
            return code == 0 && mask != 0 ? .modifiers(mask: mask) : nil
        default:
            return nil
        }
    }

    private static func line(_ fields: [String]) -> String {
        AgentWireFormat.line(fields)
    }

    private static func number(_ field: Substring) -> Int? {
        AgentWireFormat.number(field)
    }

    private static func text(_ field: Substring) -> String? {
        AgentWireFormat.unescaped(field)
    }

    private static func mask(_ field: Substring) -> Int? {
        number(field).flatMap { modifierMasks.contains($0) ? $0 : nil }
    }
}
