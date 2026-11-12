import Foundation // JSONEncoder/JSONDecoder and Data; available on Linux via swift-corelibs-foundation.

/// A recorded or synthetic stroke with its expected recognition result. One JSON file per
/// fixture under Tests/GestoCoreTests/Fixtures. Exported recordings use relative coordinates
/// (bounding-box minimum at 0, 0) and timestamps starting at 0.
public struct GestureFixture: Codable, Sendable, Equatable {
    public var name: String
    public var expected: [Direction]
    /// Omitted from JSON when `nil` (synthesized `encodeIfPresent`).
    public var expectedAction: GestureAction?
    public var points: [GesturePoint]

    /// Multiplier for rounding x/y to 2 decimal places.
    public static let coordinateScale: Double = 100
    /// Multiplier for rounding timestamps to 3 decimal places.
    public static let timestampScale: Double = 1000

    public init(name: String, expected: [Direction], expectedAction: GestureAction?, points: [GesturePoint]) {
        self.name = name
        self.expected = expected
        self.expectedAction = expectedAction
        self.points = points
    }

    /// Builds an anonymized fixture from raw screen points. `expected` and `expectedAction` are
    /// computed from the anonymized, rounded points, so the fixture is self-consistent.
    public init(
        name: String,
        recordedPoints: [GesturePoint],
        configuration: RecognizerConfiguration = .default,
        actionMap: ActionMap = .globalDefaults
    ) {
        let points = Self.anonymized(recordedPoints)
        let gesture = GestureRecognizer.recognize(points, configuration: configuration)
        self.init(
            name: name,
            expected: gesture.directions,
            expectedAction: actionMap.action(for: gesture),
            points: points
        )
    }

    /// Drops non-finite points, translates the bounding-box minimum to (0, 0), makes timestamps
    /// relative to the first remaining point (clamped to >= 0), rounds x/y to 2 and timestamps
    /// to 3 decimal places and normalizes -0 to 0. Empty input gives empty output.
    public static func anonymized(_ points: [GesturePoint]) -> [GesturePoint] {
        let finite = points.filter { $0.x.isFinite && $0.y.isFinite && $0.timestamp.isFinite }
        guard let first = finite.first else { return [] }
        var minX = first.x
        var minY = first.y
        for point in finite {
            minX = min(minX, point.x)
            minY = min(minY, point.y)
        }
        let startTime = first.timestamp
        return finite.map { point in
            GesturePoint(
                x: rounded(point.x - minX, scale: coordinateScale),
                y: rounded(point.y - minY, scale: coordinateScale),
                timestamp: rounded(max(0, point.timestamp - startTime), scale: timestampScale)
            )
        }
    }

    /// Pretty-printed, key-sorted JSON identical to the committed fixtures (no trailing newline).
    public func encodedJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Decodes a fixture file.
    public static func decoded(from data: Data) throws -> GestureFixture {
        try JSONDecoder().decode(GestureFixture.self, from: data)
    }

    /// Rounds to the given scale and normalizes -0 to 0.
    private static func rounded(_ value: Double, scale: Double) -> Double {
        let result = (value * scale).rounded() / scale
        return result == 0 ? 0 : result
    }
}
