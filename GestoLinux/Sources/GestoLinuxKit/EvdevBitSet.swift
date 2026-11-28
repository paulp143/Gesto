/// Little-endian capability bitmap as returned by the evdev ioctls EVIOCGBIT and EVIOCGPROP.
///
/// Bit `n` lives in byte `n / 8`, at position `n % 8`.
public struct EvdevBitSet: Equatable, Sendable {
    private var bytes: [UInt8]

    public init(bytes: [UInt8]) {
        self.bytes = Self.trimmed(bytes)
    }

    /// Negative bits are ignored.
    public init(bits: [Int]) {
        let valid = bits.filter { $0 >= 0 }
        var bytes = [UInt8](repeating: 0, count: (valid.max() ?? -1) / 8 + 1)
        for bit in valid { bytes[bit / 8] |= 1 << UInt8(bit % 8) }
        self.bytes = Self.trimmed(bytes)
    }

    /// `false` for negative or out-of-range bits.
    public func contains(_ bit: Int) -> Bool {
        guard bit >= 0, bit / 8 < bytes.count else { return false }
        return bytes[bit / 8] & (1 << UInt8(bit % 8)) != 0
    }

    /// All set bits in ascending order.
    public var setBits: [Int] {
        var result: [Int] = []
        for (index, byte) in bytes.enumerated() where byte != 0 {
            for position in 0..<8 where byte & (1 << UInt8(position)) != 0 {
                result.append(index * 8 + position)
            }
        }
        return result
    }

    /// Trailing zero bytes carry no information; dropping them makes equal sets compare equal.
    private static func trimmed(_ bytes: [UInt8]) -> [UInt8] {
        var bytes = bytes
        while bytes.last == 0 { bytes.removeLast() }
        return bytes
    }
}
