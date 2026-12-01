/// The messages of the daemon's control pipe (issue #177): a new tolerance as the 8 bytes of the `Double`
/// bit pattern, little endian. Pure, so the byte handling is tested without a reader thread.
public struct ToleranceControlDecoder: Sendable {
    /// Bytes of a message that arrived in pieces. A pipe write of 8 bytes is atomic, so this stays empty in
    /// practice; it is kept for correctness.
    private var remainder: [UInt8] = []

    public init() {}

    /// The bytes the writer sends for `length`.
    public static func encode(_ length: Double) -> [UInt8] {
        let bits = length.bitPattern
        return (0..<8).map { UInt8(truncatingIfNeeded: bits >> UInt64(8 * $0)) }
    }

    /// Adds `bytes` and returns the newest usable length (finite and above zero) among the complete
    /// messages, or `nil` if there is none. Unusable values are skipped.
    public mutating func append<Bytes: Collection>(_ bytes: Bytes) -> Double? where Bytes.Element == UInt8 {
        remainder.append(contentsOf: bytes)
        var newest: Double?
        var index = 0
        while remainder.count - index >= 8 {
            var bits: UInt64 = 0
            for offset in 0..<8 {
                bits |= UInt64(remainder[index + offset]) << UInt64(8 * offset)
            }
            let length = Double(bitPattern: bits)
            if length.isFinite, length > 0 { newest = length }
            index += 8
        }
        remainder.removeFirst(index)
        return newest
    }
}
