/// The line protocol between the daemon and the agent (issue #172): one message per line, fields
/// separated by a tab, text fields escaped (`\` → `\\`, tab → `\t`, newline → `\n`) so a field never
/// contains a separator. Pure and without imports: both processes share it.
public enum AgentWireFormat {
    /// Longest accepted line in bytes, without the newline. Longer lines are dropped.
    public static let maximumLineBytes = 16_384
    /// Longest selected text in UTF-8 bytes that `search-files` carries (issue #230). The core cuts a query to 200
    /// characters, so this only bounds a damaged or hostile line.
    public static let maximumQueryBytes = 1024
    /// Longest host and longest path that `page` carries (issue #336), in UTF-8 bytes. The agent drops a longer path
    /// before it sends; these only bound a damaged or hostile line.
    public static let maximumPageHostBytes = 255
    public static let maximumPagePathBytes = 8192

    // MARK: Encoding

    /// One line with a trailing newline.
    public static func encode(_ message: DaemonToAgent) -> String {
        switch message {
        case .hudShow:
            return line(["hud-show"])
        case .hudUpdate(let arrows, let label):
            return line(["hud-update", escaped(arrows), escaped(label)])
        case .hudHide:
            return line(["hud-hide"])
        case .hudText(let text, let milliseconds):
            return line(["hud-text", escaped(text), String(milliseconds)])
        case .helpBar(let title, let rows, let seconds):
            var fields = ["help-bar", escaped(title), String(seconds)]
            for row in rows {
                fields.append(escaped(row.arrows))
                fields.append(escaped(row.label))
            }
            return line(fields)
        case .helpBarHide:
            return line(["help-bar-hide"])
        case .tray(.running):
            return line(["tray", "running"])
        case .tray(.paused):
            return line(["tray", "paused"])
        case .tray(.attention(let text)):
            return line(["tray", "attention", escaped(text)])
        case .problem(let title, let body):
            return line(["problem", escaped(title), escaped(body)])
        case .strokeBegin:
            return line(["stroke-begin"])
        case .trailPoint:
            return line(["trail-point"])
        case .overlayStyle(let style):
            var fields = ["overlay-style"]
            fields.append(contentsOf: anchorFields(for: style.hud))
            fields.append(contentsOf: anchorFields(for: style.helpBar))
            fields.append(String(style.trailWidth))
            fields.append(style.trailColor.map(hex) ?? "accent")
            return line(fields)
        case .trailEffects(let effects):
            return line(["trail-effects", effects.showsGlow ? "1" : "0", effects.showsArrow ? "1" : "0", String(effects.arrowPercent)])
        case .updateSetting(let enabled):
            return line(["update-setting", enabled ? "1" : "0"])
        case .searchMenuOpen(let items):
            var fields = ["search-menu-open"]
            for item in items {
                switch item.kind {
                case .web(let template): fields.append(contentsOf: ["web", escaped(item.title), escaped(template)])
                case .files: fields.append(contentsOf: ["files", escaped(item.title), ""])
                }
            }
            return line(fields)
        case .searchMenuClose:
            return line(["search-menu-close"])
        case .launchFiles:
            return line(["launch-files"])
        case .functionMenuOpen(let id, let items):
            var fields = ["function-menu-open", String(id)]
            for item in items {
                fields.append(contentsOf: [escaped(item.iconName), escaped(item.title), escaped(item.shortcutLabel)])
            }
            return line(fields)
        case .functionMenuClose:
            return line(["function-menu-close"])
        case .pageWatch(let enabled, let number):
            return line(["page-watch", enabled ? "1" : "0", String(number)])
        case .pageRecheck(let number):
            return line(["page-recheck", String(number)])
        }
    }

    /// One line with a trailing newline.
    public static func encode(_ message: AgentToDaemon) -> String {
        switch message {
        case .ready(let hud, let trail): line(["ready", hud ? "1" : "0", trail ? "1" : "0"])
        case .openSettings: line(["open-settings"])
        case .togglePause: line(["toggle-pause"])
        case .quit: line(["quit"])
        case .searchFiles(let query): line(["search-files", escaped(query)])
        case .filesLaunchFailed: line(["files-launch-failed"])
        case .functionMenuChoose(let id, let index): line(["function-menu-choose", String(id), String(index)])
        case .page(let number, let host, let path): line(["page", String(number), escaped(host), escaped(path)])
        case .pageNone(let number): line(["page-none", String(number)])
        }
    }

    // MARK: Decoding

    /// `line` without its newline. `nil` for an unknown kind, a wrong number of fields, a bad number
    /// or a bad escape: a damaged line is dropped, never guessed.
    public static func decodeDaemonMessage(_ line: Substring) -> DaemonToAgent? {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard let kind = fields.first else { return nil }
        let arguments = fields.dropFirst()
        switch (kind, arguments.count) {
        case ("hud-show", 0):
            return .hudShow
        case ("hud-update", 2):
            guard let arrows = unescaped(arguments[arguments.startIndex]),
                  let label = unescaped(arguments[arguments.startIndex + 1]) else { return nil }
            return .hudUpdate(arrows: arrows, label: label)
        case ("hud-hide", 0):
            return .hudHide
        case ("hud-text", 2):
            guard let text = unescaped(arguments[arguments.startIndex]),
                  let milliseconds = number(arguments[arguments.startIndex + 1]) else { return nil }
            return .hudText(text, milliseconds: milliseconds)
        case ("help-bar", 2...):
            guard (arguments.count - 2).isMultiple(of: 2),
                  let title = unescaped(arguments[arguments.startIndex]),
                  let seconds = number(arguments[arguments.startIndex + 1]) else { return nil }
            var rows: [HelpBarRow] = []
            var index = arguments.startIndex + 2
            while index < arguments.endIndex {
                guard let arrows = unescaped(arguments[index]), let label = unescaped(arguments[index + 1]) else { return nil }
                rows.append(HelpBarRow(arrows: arrows, label: label))
                index += 2
            }
            return .helpBar(title: title, rows: rows, seconds: seconds)
        case ("help-bar-hide", 0):
            return .helpBarHide
        case ("tray", 1):
            switch arguments[arguments.startIndex] {
            case "running": return .tray(.running)
            case "paused": return .tray(.paused)
            default: return nil
            }
        case ("tray", 2):
            guard arguments[arguments.startIndex] == "attention",
                  let text = unescaped(arguments[arguments.startIndex + 1]) else { return nil }
            return .tray(.attention(text))
        case ("problem", 2):
            guard let title = unescaped(arguments[arguments.startIndex]),
                  let body = unescaped(arguments[arguments.startIndex + 1]) else { return nil }
            return .problem(title: title, body: body)
        case ("stroke-begin", 0):
            return .strokeBegin
        case ("trail-point", 0):
            return .trailPoint
        case ("overlay-style", 8):
            let start = arguments.startIndex
            guard let hud = anchor(arguments[start], arguments[start + 1], arguments[start + 2]),
                  let helpBar = anchor(arguments[start + 3], arguments[start + 4], arguments[start + 5]),
                  let width = number(arguments[start + 6]),
                  OverlayStyleMessage.widthRange.contains(width) else { return nil }
            let colorField = arguments[start + 7]
            var color: UInt32?
            if colorField != "accent" {
                guard let parsed = hexColor(colorField) else { return nil }
                color = parsed
            }
            return .overlayStyle(OverlayStyleMessage(hud: hud, helpBar: helpBar, trailWidth: width, trailColor: color))
        case ("trail-effects", 3):
            let start = arguments.startIndex
            guard let glow = flag(arguments[start]), let arrow = flag(arguments[start + 1]),
                  let percent = number(arguments[start + 2]),
                  TrailEffectsMessage.arrowPercentRange.contains(percent) else { return nil }
            return .trailEffects(TrailEffectsMessage(showsGlow: glow, showsArrow: arrow, arrowPercent: percent))
        case ("update-setting", 1):
            guard let enabled = flag(arguments[arguments.startIndex]) else { return nil }
            return .updateSetting(enabled: enabled)
        case ("search-menu-open", 3...):
            guard let items = searchMenuItems(arguments) else { return nil }
            return .searchMenuOpen(items)
        case ("search-menu-close", 0):
            return .searchMenuClose
        case ("launch-files", 0):
            return .launchFiles
        case ("function-menu-open", 4...):
            guard let items = functionMenuItems(arguments) else { return nil }
            return .functionMenuOpen(id: items.id, items: items.rows)
        case ("function-menu-close", 0):
            return .functionMenuClose
        case ("page-watch", 2):
            guard let enabled = flag(arguments[arguments.startIndex]),
                  let number = number(arguments[arguments.startIndex + 1]) else { return nil }
            return .pageWatch(enabled: enabled, number: number)
        case ("page-recheck", 1):
            guard let number = number(arguments[arguments.startIndex]) else { return nil }
            return .pageRecheck(number: number)
        default:
            return nil
        }
    }

    /// `line` without its newline; same rules as `decodeDaemonMessage`.
    public static func decodeAgentMessage(_ line: Substring) -> AgentToDaemon? {
        let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard let kind = fields.first else { return nil }
        switch (kind, fields.count - 1) {
        case ("ready", 1):
            // Written by an agent from before issue #177: it cannot draw a trail.
            switch fields[1] {
            case "1": return .ready(hud: true, trail: false)
            case "0": return .ready(hud: false, trail: false)
            default: return nil
            }
        case ("ready", 2):
            guard let hud = flag(fields[1]), let trail = flag(fields[2]) else { return nil }
            return .ready(hud: hud, trail: trail)
        case ("open-settings", 0): return .openSettings
        case ("toggle-pause", 0): return .togglePause
        case ("quit", 0): return .quit
        case ("search-files", 1):
            guard let query = unescaped(fields[1]), !query.isEmpty,
                  query.utf8.count <= maximumQueryBytes else { return nil }
            return .searchFiles(query: query)
        case ("files-launch-failed", 0): return .filesLaunchFailed
        case ("function-menu-choose", 2):
            guard let id = number(fields[1]), let index = number(fields[2]) else { return nil }
            return .functionMenuChoose(id: id, index: index)
        case ("page", 3):
            // A page has a number and a host; the path may be empty (the root page). Both are bounded.
            guard let number = number(fields[1]),
                  let host = unescaped(fields[2]), !host.isEmpty, host.utf8.count <= maximumPageHostBytes,
                  let path = unescaped(fields[3]), path.utf8.count <= maximumPagePathBytes else { return nil }
            return .page(number: number, host: host, path: path)
        case ("page-none", 1):
            return number(fields[1]).map { .pageNone(number: $0) }
        default: return nil
        }
    }

    /// Fields after `function-menu-open`: the menu id, then one triplet (icon, title, shortcut label) per row.
    /// Rows must be at least one and at most `FunctionMenuItem.maximumCount`; an empty title is a damaged line.
    private static func functionMenuItems(_ arguments: ArraySlice<Substring>) -> (id: Int, rows: [FunctionMenuItem])? {
        guard (arguments.count - 1).isMultiple(of: 3),
              let id = number(arguments[arguments.startIndex]) else { return nil }
        let rowCount = (arguments.count - 1) / 3
        guard rowCount <= FunctionMenuItem.maximumCount else { return nil }
        var rows: [FunctionMenuItem] = []
        var index = arguments.startIndex + 1
        while index < arguments.endIndex {
            guard let icon = unescaped(arguments[index]),
                  let title = unescaped(arguments[index + 1]),
                  let label = unescaped(arguments[index + 2]),
                  !title.isEmpty else { return nil }
            rows.append(FunctionMenuItem(iconName: icon, title: title, shortcutLabel: label))
            index += 3
        }
        return (id, rows)
    }

    // MARK: Helpers

    /// `"1"` or `"0"`; anything else is `nil`. Internal: `UpdateWireFormat` shares it.
    static func flag(_ field: Substring) -> Bool? {
        switch field {
        case "1": true
        case "0": false
        default: nil
        }
    }

    /// The rows of `search-menu-open`: three fields each. `nil` if the count is not a multiple of three or above
    /// `SearchMenuItem.maximumCount`, a title is empty, a kind is unknown, a `web` row has no template, a `files` row
    /// has one, or an escape is invalid.
    private static func searchMenuItems(_ fields: ArraySlice<Substring>) -> [SearchMenuItem]? {
        guard !fields.isEmpty, fields.count.isMultiple(of: 3),
              fields.count / 3 <= SearchMenuItem.maximumCount else { return nil }
        var items: [SearchMenuItem] = []
        var index = fields.startIndex
        while index < fields.endIndex {
            guard let title = unescaped(fields[index + 1]), !title.isEmpty,
                  let template = unescaped(fields[index + 2]) else { return nil }
            switch fields[index] {
            case "web":
                guard !template.isEmpty else { return nil }
                items.append(SearchMenuItem(title: title, kind: .web(urlTemplate: template)))
            case "files":
                guard template.isEmpty else { return nil }
                items.append(SearchMenuItem(title: title, kind: .files))
            default:
                return nil
            }
            index += 3
        }
        return items
    }

    /// Mode, x and y of an anchor: "pointer\t0\t0" or "screen\t<x>\t<y>" (issue #177).
    private static func anchorFields(for anchor: OverlayStyleMessage.Anchor) -> [String] {
        switch anchor {
        case .pointer: ["pointer", "0", "0"]
        case .screen(let x, let y): ["screen", String(x), String(y)]
        }
    }

    /// A pointer anchor needs numbers in range too, so a damaged line is not half read.
    private static func anchor(_ mode: Substring, _ x: Substring, _ y: Substring) -> OverlayStyleMessage.Anchor? {
        guard let xPermille = number(x), let yPermille = number(y),
              xPermille <= OverlayStyleMessage.maximumPermille,
              yPermille <= OverlayStyleMessage.maximumPermille else { return nil }
        switch mode {
        case "pointer": return .pointer
        case "screen": return .screen(xPermille: xPermille, yPermille: yPermille)
        default: return nil
        }
    }

    /// Six uppercase hex digits.
    private static func hex(_ color: UInt32) -> String {
        let digits = String(color & 0xFFFFFF, radix: 16, uppercase: true)
        return String(repeating: "0", count: 6 - digits.count) + digits
    }

    /// Exactly six hex digits in any case, no prefix.
    private static func hexColor(_ field: Substring) -> UInt32? {
        guard field.count == 6, field.allSatisfy(\.isHexDigit) else { return nil }
        return UInt32(field, radix: 16)
    }

    /// Internal: `UpdateWireFormat` shares it.
    static func line(_ fields: [String]) -> String {
        var result = fields[0]
        for field in fields.dropFirst() {
            result.append("\t")
            result.append(field)
        }
        result.append("\n")
        return result
    }

    /// Works on Unicode scalars: Swift treats "\r\n" as one Character, so a comparison with "\n" would let
    /// that newline through and break the framing. Internal: `ShellWireFormat` shares it.
    static func escaped(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": result.append(contentsOf: "\\\\".unicodeScalars)
            case "\t": result.append(contentsOf: "\\t".unicodeScalars)
            case "\n": result.append(contentsOf: "\\n".unicodeScalars)
            default: result.append(scalar)
            }
        }
        return String(result)
    }

    /// `nil` for an escape other than `\\`, `\t`, `\n` or a trailing backslash. Internal: `ShellWireFormat` shares it.
    static func unescaped(_ field: Substring) -> String? {
        var result = String.UnicodeScalarView()
        var iterator = field.unicodeScalars.makeIterator()
        while let scalar = iterator.next() {
            guard scalar == "\\" else {
                result.append(scalar)
                continue
            }
            switch iterator.next() {
            case "\\": result.append("\\")
            case "t": result.append("\t")
            case "n": result.append("\n")
            default: return nil
            }
        }
        return String(result)
    }

    /// A non-negative decimal number; no sign, no spaces, no overflow. Internal: `UpdateWireFormat` shares it.
    static func number(_ field: Substring) -> Int? {
        guard !field.isEmpty, field.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { return nil }
        return Int(field)
    }
}

/// Splits a byte stream into lines without their newline. Bytes of a partial line wait for the next
/// `append`. A line longer than `AgentWireFormat.maximumLineBytes` is dropped up to its newline.
public struct LineSplitter {
    private var pending: [UInt8] = []
    private var isDiscarding = false
    /// `true` once a line was dropped for its length, for a receiver that ends the connection then.
    public private(set) var hasDroppedLine = false

    public init() {
        pending.reserveCapacity(256)
    }

    public mutating func append(_ bytes: UnsafeRawBufferPointer) -> [Substring] {
        var lines: [Substring] = []
        for byte in bytes {
            if byte == 0x0A {
                if isDiscarding {
                    isDiscarding = false
                } else {
                    lines.append(Substring(String(decoding: pending, as: UTF8.self)))
                }
                forgetPending()
            } else if !isDiscarding {
                if pending.count >= AgentWireFormat.maximumLineBytes {
                    isDiscarding = true
                    hasDroppedLine = true
                    forgetPending()
                } else {
                    pending.append(byte)
                }
            }
        }
        return lines
    }

    /// Empties the line buffer and keeps its capacity. The bytes are overwritten first: a line can carry the
    /// selected text, which must not stay in the buffer until a later line happens to cover it.
    private mutating func forgetPending() {
        for index in pending.indices { pending[index] = 0 }
        pending.removeAll(keepingCapacity: true)
    }
}
