/// Converts a stroke of mouse points into a `Gesture` made of the four main directions.
///
/// Usage per stroke: call `append(_:)` for every mouse event, then `finish()` when the stroke
/// ends. Recognition result is only available at the end of the stroke. The recognizer reads
/// no clock and calls no system API, so recorded paths give reproducible results.
public struct GestureRecognizer: Sendable {
    public let configuration: RecognizerConfiguration

    public init(configuration: RecognizerConfiguration = .default) {
        self.configuration = configuration
    }

    /// Classifies a segment vector (screen coordinates, `y` down).
    ///
    /// - Unambiguous horizontal: `|dy| <= |dx| * unambiguousRatio`.
    /// - Unambiguous vertical: `|dx| <= |dy| * unambiguousRatio`.
    /// - Otherwise (near-diagonal): keep `previous` if it is one of the two candidate
    ///   directions, else use the dominant component (ties go horizontal).
    static func classify(dx: Double, dy: Double, previous: Direction?, unambiguousRatio: Double) -> Direction {
        let absX = abs(dx)
        let absY = abs(dy)
        let horizontal: Direction = dx >= 0 ? .right : .left
        let vertical: Direction = dy >= 0 ? .down : .up

        if absY <= absX * unambiguousRatio { return horizontal }
        if absX <= absY * unambiguousRatio { return vertical }
        if let previous, previous == horizontal || previous == vertical { return previous }
        return absX >= absY ? horizontal : vertical
    }
}
