/// Glow and arrow of the macOS trail (issues #303, #304, #306). Stored under "trailEffects" as
/// {"glow"?: Bool, "arrow"?: Bool, "arrowSize"?: percent}. The key, and each field inside it, is written
/// only when it differs from the default, so unchanged settings follow the defaults of future versions.
/// Linux reads and keeps the value but does not use it.
public struct TrailEffects: Hashable, Sendable {
    /// Off: the measurement in issue #304 (18.12.2026) exceeded the threshold, about +2.4 percentage points
    /// CPU in Gesto and +6.2 in WindowServer while drawing. The user can turn it on in Appearance › Line › Advanced.
    public static let defaultShowsGlow = false
    public static let defaultShowsArrow = true
    /// Arrow size in percent of the base length (`TrailArrowHead.length(lineWidth:scale:)`).
    public static let arrowScaleRange: ClosedRange<Int> = 50...200
    public static let arrowScaleStep = 10
    public static let defaultArrowScalePercent = 100
    public static let `default` = TrailEffects()

    public var showsGlow: Bool
    public var showsArrow: Bool
    /// Clamped to `arrowScaleRange`. Change it through `setArrowScalePercent(_:)`.
    public private(set) var arrowScalePercent: Int

    /// Factor on the base arrow length, `arrowScalePercent / 100`.
    public var arrowScale: Double { Double(arrowScalePercent) / 100 }

    /// Clamps `arrowScalePercent` to `arrowScaleRange`.
    public init(
        showsGlow: Bool = TrailEffects.defaultShowsGlow,
        showsArrow: Bool = TrailEffects.defaultShowsArrow,
        arrowScalePercent: Int = TrailEffects.defaultArrowScalePercent
    ) {
        self.showsGlow = showsGlow
        self.showsArrow = showsArrow
        self.arrowScalePercent = Self.clamped(arrowScalePercent)
    }

    /// Sets the arrow size, clamped to `arrowScaleRange`.
    public mutating func setArrowScalePercent(_ percent: Int) {
        arrowScalePercent = Self.clamped(percent)
    }

    private static func clamped(_ percent: Int) -> Int {
        min(max(percent, arrowScaleRange.lowerBound), arrowScaleRange.upperBound)
    }
}

/// Stored value that never fails to decode. A non-object takes `.default`; inside the object each
/// missing, mistyped or unknown field takes its own default.
struct LossyTrailEffects: Decodable {
    let value: TrailEffects

    init(from decoder: any Decoder) throws {
        guard let json = try? JSONValue(from: decoder), case .object(let fields) = json else {
            value = .default
            return
        }
        var effects = TrailEffects.default
        if case .bool(let glow)? = fields["glow"] {
            effects.showsGlow = glow
        }
        if case .bool(let arrow)? = fields["arrow"] {
            effects.showsArrow = arrow
        }
        // Limited before `Int(_:)`, which traps for values outside the Int range (e.g. 1e300).
        if case .number(let number)? = fields["arrowSize"], number.isFinite {
            effects.setArrowScalePercent(Int(min(max(number.rounded(), -1_000_000), 1_000_000)))
        }
        value = effects
    }
}

/// Encoded form with only the fields that differ from the default, e.g. {"arrowSize":150,"glow":false}.
struct EncodedTrailEffects: Encodable {
    let glow: Bool?
    let arrow: Bool?
    let arrowSize: Int?

    init(_ effects: TrailEffects) {
        glow = effects.showsGlow == TrailEffects.defaultShowsGlow ? nil : effects.showsGlow
        arrow = effects.showsArrow == TrailEffects.defaultShowsArrow ? nil : effects.showsArrow
        arrowSize = effects.arrowScalePercent == TrailEffects.defaultArrowScalePercent ? nil : effects.arrowScalePercent
    }

    private enum CodingKeys: String, CodingKey {
        case glow
        case arrow
        case arrowSize
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(glow, forKey: .glow)
        try container.encodeIfPresent(arrow, forKey: .arrow)
        try container.encodeIfPresent(arrowSize, forKey: .arrowSize)
    }
}
