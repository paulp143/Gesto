/// A single sampled mouse position of a stroke.
///
/// `x`/`y` are screen coordinates with the origin top-left and `y` growing downward.
/// `timestamp` is in seconds relative to an arbitrary monotonic reference. It is stored for
/// recorded paths but not used for direction classification yet.
public struct GesturePoint: Sendable, Equatable, Codable {
    public var x: Double
    public var y: Double
    public var timestamp: Double

    public init(x: Double, y: Double, timestamp: Double) {
        self.x = x
        self.y = y
        self.timestamp = timestamp
    }
}
