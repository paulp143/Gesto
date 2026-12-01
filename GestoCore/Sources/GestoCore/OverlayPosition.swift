/// Point on a screen's visible frame in per mille: x 0 = left edge, 1000 = right edge;
/// y 0 = top edge, 1000 = bottom edge. Both components are clamped to 0...1000.
///
/// Whole numbers, so the stored form always encodes (see `GestoSettings`).
public struct RelativePoint: Hashable, Sendable {
    public static let scale = 1000

    public let x: Int
    public let y: Int

    public init(x: Int, y: Int) {
        self.x = min(max(x, 0), Self.scale)
        self.y = min(max(y, 0), Self.scale)
    }
}

/// Where an overlay (HUD or help bar) appears (issue #177).
public enum OverlayPosition: Hashable, Sendable {
    /// HUD: where the stroke started. Help bar: where the pointer is when it appears.
    case pointer
    /// Fixed point on the visible frame of the screen.
    case screen(RelativePoint)

    /// Default of the HUD and the help bar: horizontally centered at the bottom.
    public static let bottomCenter = OverlayPosition.screen(RelativePoint(x: 500, y: 1000))
}

/// Named positions offered in the settings, in display order.
public enum OverlayPreset: String, CaseIterable, Sendable {
    case bottomCenter, center, topCenter, topLeft, topRight, bottomLeft, bottomRight, pointer

    /// The position this preset stands for.
    public var position: OverlayPosition {
        switch self {
        case .bottomCenter: .bottomCenter
        case .center: .screen(RelativePoint(x: 500, y: 500))
        case .topCenter: .screen(RelativePoint(x: 500, y: 0))
        case .topLeft: .screen(RelativePoint(x: 0, y: 0))
        case .topRight: .screen(RelativePoint(x: 1000, y: 0))
        case .bottomLeft: .screen(RelativePoint(x: 0, y: 1000))
        case .bottomRight: .screen(RelativePoint(x: 1000, y: 1000))
        case .pointer: .pointer
        }
    }

    /// The preset whose position equals `position`, or `nil` for a custom (dragged) position.
    public static func matching(_ position: OverlayPosition) -> OverlayPreset? {
        allCases.first { $0.position == position }
    }
}

/// Colour of the trail line.
public enum TrailColor: Hashable, Sendable {
    /// The platform accent colour (macOS controlAccentColor, Linux #3584E4).
    case accent
    /// 0xRRGGBB. Build it with `TrailColor.rgb(masking:)` so the value never exceeds 24 bit.
    case rgb(UInt32)

    /// `.rgb(value & 0xFFFFFF)`.
    public static func rgb(masking value: UInt32) -> TrailColor {
        .rgb(value & 0xFFFFFF)
    }

    /// Parses "#RRGGBB" (exactly 7 characters, hex digits in any case). Everything else gives `nil`.
    public init?(hex: String) {
        guard hex.count == 7, hex.first == "#" else { return nil }
        let digits = hex.dropFirst()
        guard digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16) else { return nil }
        self = .rgb(masking: value)
    }

    /// "#RRGGBB" in uppercase for `.rgb` (masked to 24 bit), `nil` for `.accent`.
    public var hexString: String? {
        guard case .rgb(let value) = self else { return nil }
        let digits = String(value & 0xFFFFFF, radix: 16, uppercase: true)
        return "#" + String(repeating: "0", count: 6 - digits.count) + digits
    }
}

/// Look of the trail line during a stroke (issue #177).
public struct TrailStyle: Hashable, Sendable {
    public static let widthRange: ClosedRange<Int> = 1...12
    public static let defaultWidth = 4
    /// Fixed opacity of the line, as before issue #177.
    public static let opacity = 0.85
    public static let `default` = TrailStyle()

    public let width: Int
    public let color: TrailColor

    /// Clamps `width` to `widthRange`.
    public init(width: Int = TrailStyle.defaultWidth, color: TrailColor = .accent) {
        self.width = min(max(width, Self.widthRange.lowerBound), Self.widthRange.upperBound)
        self.color = color
    }
}

/// Stored value that never fails to decode: {"mode":"pointer"} or {"mode":"screen","x":n,"y":n}.
/// A non-object, a missing or unknown mode takes `.bottomCenter`. In "screen" a missing or
/// non-numeric x takes 500 and y takes 1000; other numbers are rounded and clamped to 0...1000.
struct LossyOverlayPosition: Decodable {
    let value: OverlayPosition

    init(from decoder: any Decoder) throws {
        guard let json = try? JSONValue(from: decoder),
              case .object(let fields) = json,
              case .string(let mode)? = fields["mode"] else {
            value = .bottomCenter
            return
        }
        switch mode {
        case "pointer":
            value = .pointer
        case "screen":
            value = .screen(RelativePoint(
                x: Self.permille(fields["x"]) ?? 500,
                y: Self.permille(fields["y"]) ?? 1000
            ))
        default:
            value = .bottomCenter
        }
    }

    /// The number rounded to a whole number and limited so the conversion to `Int` cannot trap;
    /// `nil` for anything that is not a finite number.
    private static func permille(_ value: JSONValue?) -> Int? {
        guard case .number(let number)? = value, number.isFinite else { return nil }
        return Int(min(max(number.rounded(), -1_000_000), 1_000_000))
    }
}

/// Encoded form: {"mode":"pointer"} or {"mode":"screen","x":250,"y":100}.
struct EncodedOverlayPosition: Encodable {
    let mode: String
    let x: Int?
    let y: Int?

    init(_ position: OverlayPosition) {
        switch position {
        case .pointer:
            mode = "pointer"
            x = nil
            y = nil
        case .screen(let point):
            mode = "screen"
            x = point.x
            y = point.y
        }
    }
}

/// Stored value that never fails to decode: {"width": n, "color": "accent" | "#RRGGBB"}. A non-object
/// takes `.default`; a non-numeric width takes 4 (a number is rounded and clamped); a color that is
/// neither "accent" nor valid hex takes `.accent`.
struct LossyTrailStyle: Decodable {
    let value: TrailStyle

    init(from decoder: any Decoder) throws {
        guard let json = try? JSONValue(from: decoder), case .object(let fields) = json else {
            value = .default
            return
        }
        var width = TrailStyle.defaultWidth
        if case .number(let number)? = fields["width"], number.isFinite {
            width = Int(min(max(number.rounded(), -1_000_000), 1_000_000))
        }
        var color = TrailColor.accent
        if case .string(let text)? = fields["color"], let parsed = TrailColor(hex: text) {
            color = parsed
        }
        value = TrailStyle(width: width, color: color)
    }
}

/// Encoded form: {"color":"accent","width":4} or {"color":"#3584E4","width":7}.
struct EncodedTrailStyle: Encodable {
    let color: String
    let width: Int

    init(_ style: TrailStyle) {
        color = style.color.hexString ?? "accent"
        width = style.width
    }
}
