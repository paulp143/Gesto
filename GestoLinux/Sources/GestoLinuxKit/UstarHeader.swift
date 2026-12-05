/// One entry of a tar listing that passed the header checks (issue #206).
public struct UstarEntry: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case file
        case directory
    }

    public let path: String
    public let kind: Kind
    public let size: Int

    public init(path: String, kind: Kind, size: Int) {
        self.path = path
        self.kind = kind
        self.size = size
    }
}

/// Reads plain POSIX ustar headers and nothing else (issue #206). The update helper walks the listing of a
/// downloaded archive with this before it unpacks anything: links, devices, pax and GNU extensions, base-256
/// sizes and bad checksums are all `.invalid`, so the archive can only hold regular files and directories.
/// Pure: no imports, so the rules run in the macOS tests as well.
public enum UstarHeader {
    public static let blockSize = 512

    public enum Parsed: Equatable, Sendable {
        case entry(UstarEntry)
        /// A block of zeros. Two in a row end the archive; the caller counts them.
        case endOfArchive
        case invalid
    }

    /// The number of 512-byte data blocks that follow a header of an entry of `size` bytes.
    public static func dataBlocks(forSize size: Int) -> Int {
        (size + blockSize - 1) / blockSize
    }

    public static func parse(_ block: [UInt8]) -> Parsed {
        guard block.count == blockSize else { return .invalid }
        if block.allSatisfy({ $0 == 0 }) { return .endOfArchive }
        guard hasUstarMagic(block), checksumMatches(block) else { return .invalid }

        let kind: UstarEntry.Kind
        switch block[156] {
        case UInt8(ascii: "0"), 0: kind = .file
        case UInt8(ascii: "5"): kind = .directory
        default: return .invalid
        }
        guard let size = octal(block[124..<136]) else { return .invalid }
        if kind == .directory && size != 0 { return .invalid }
        guard let name = text(block[0..<100]), let prefix = text(block[345..<500]) else { return .invalid }
        var path = prefix.isEmpty ? name : prefix + "/" + name
        // tar unpacks a regular file whose name ends in a slash as a folder: the two readers would disagree.
        if kind == .file && path.hasSuffix("/") { return .invalid }
        if path.hasSuffix("/") { path.removeLast() }
        return .entry(UstarEntry(path: path, kind: kind, size: size))
    }

    // MARK: Fields

    /// `"ustar\0"` followed by the version `"00"`: the POSIX header that `tar --format=ustar` writes. The old GNU
    /// magic (`"ustar "`) keeps other data where the prefix field is, so tar and this reader would disagree on the
    /// path: it is refused.
    private static func hasUstarMagic(_ block: [UInt8]) -> Bool {
        Array(block[257..<265]) == Array("ustar".utf8) + [0, UInt8(ascii: "0"), UInt8(ascii: "0")]
    }

    /// The sum of all header bytes with the checksum field counted as spaces.
    private static func checksumMatches(_ block: [UInt8]) -> Bool {
        guard let stored = octal(block[148..<156]) else { return false }
        var sum = 0
        for (index, byte) in block.enumerated() {
            sum += (148..<156).contains(index) ? 0x20 : Int(byte)
        }
        return sum == stored
    }

    /// Octal digits, ended by NUL or a space; leading spaces are allowed for the checksum. Base-256 (high bit
    /// set) has no digit and is invalid. An empty field is invalid, a field that overflows `Int` too.
    private static func octal(_ field: ArraySlice<UInt8>) -> Int? {
        var value = 0
        var digits = 0
        var ended = false
        for byte in field {
            if byte == 0 || byte == UInt8(ascii: " ") {
                if digits > 0 { ended = true }
                continue
            }
            guard !ended, byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "7") else { return nil }
            let (shifted, overflow) = value.multipliedReportingOverflow(by: 8)
            guard !overflow else { return nil }
            value = shifted + Int(byte - UInt8(ascii: "0"))
            digits += 1
        }
        return digits > 0 ? value : nil
    }

    /// Bytes up to the first NUL as UTF-8; invalid UTF-8 is `nil`.
    private static func text(_ field: ArraySlice<UInt8>) -> String? {
        let bytes = field.prefix { $0 != 0 }
        // Invalid sequences decode to U+FFFD, so a lossless round trip shows the bytes were valid.
        let decoded = String(decoding: bytes, as: UTF8.self)
        return decoded.utf8.elementsEqual(bytes) ? decoded : nil
    }
}
