/// Building a gesture with direction buttons instead of drawing it (issue #172).
public enum GestureEntry {
    /// Appends `direction` unless it repeats the last one (the recognizer merges repeats, so such a gesture
    /// could never be drawn) or `maximum` directions are reached.
    public static func appending(_ direction: Direction, to gesture: Gesture, maximum: Int) -> Gesture {
        guard gesture.directions.count < maximum, gesture.directions.last != direction else { return gesture }
        return Gesture(gesture.directions + [direction])
    }

    /// The gesture without its last direction; empty stays empty.
    public static func removingLast(from gesture: Gesture) -> Gesture {
        Gesture(Array(gesture.directions.dropLast()))
    }
}
