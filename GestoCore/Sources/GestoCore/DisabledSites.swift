/// Host and link-path normalization and matching for "disable gestures on this website" (issue #107).
///
/// Hosts are handled for domain entries; paths only for link entries the user typed in (never queries,
/// fragments or titles). Pure Swift (no Foundation): `contains` runs once per secondary-button down
/// while a supported browser is frontmost.
public enum DisabledSites {
    /// Maximum length of a normalized host name (RFC 1035).
    public static let maximumHostLength = 253
    /// Maximum length of one label.
    public static let maximumLabelLength = 63

    /// Canonical form of `host`, or `nil` if it is not a plain host name or IP address.
    ///
    /// Host names: ASCII letters (lowercased), digits, `-`, `_` and `.`; non-empty labels of at most
    /// 63 bytes; at most 253 bytes; one trailing dot is removed; a leading `www.` is removed (repeatedly)
    /// as long as at least two labels remain (`www.com` stays). A name whose last label is all digits
    /// must be a dotted-decimal IPv4 address (four parts 0...255, no leading zeros).
    /// IPv6: with or without brackets, hex digits, `:` and `.`, 2...7 colons, at most one `::`;
    /// stored lowercased without brackets. Zone IDs are rejected.
    /// Rejected: empty input, whitespace, schemes, ports, paths, userinfo, `%`, non-ASCII (IDNs must
    /// be punycode). Idempotent: `normalize(normalize(x)!) == normalize(x)`.
    public static func normalize(host: String) -> String? {
        normalized(host)?.host
    }

    /// `true` if `host` (normalized here) equals an entry of `sites` or is a subdomain of one,
    /// matching only on label boundaries: `docs.example.com` matches `example.com`,
    /// `notexample.com` does not. IP addresses match exactly only. `false` for an empty set
    /// (checked first, no work) or a host that does not normalize.
    /// `sites` must contain normalized entries (as `GestoSettings.disabledSites` guarantees).
    public static func contains(host: String, in sites: Set<String>) -> Bool {
        if sites.isEmpty { return false }
        guard let candidate = normalized(host) else { return false }
        return contains(candidate: candidate, in: sites)
    }

    /// `contains(host:in:)` for a host that was already normalized, so a caller that also needs the
    /// normalized host (link matching) normalizes it only once per press.
    static func contains(candidate: (host: String, isIPAddress: Bool), in sites: Set<String>) -> Bool {
        if sites.isEmpty { return false }
        if sites.contains(candidate.host) { return true }
        if candidate.isIPAddress { return false }
        var suffix = Substring(candidate.host)
        while let dot = suffix.firstIndex(of: ".") {
            suffix = suffix[suffix.index(after: dot)...]
            if sites.contains(String(suffix)) { return true }
        }
        return false
    }

    /// Canonical link path. Cuts at the first `?` or `#`; prefixes `/` if missing; percent-encodes bytes
    /// outside 0x21...0x7E and the characters `"` `<` `>` `[` `\` `]` `^` `` ` `` `{` `|` `}` as `%XX`
    /// (uppercase), so a path the browser reports raw or encoded gives the same result; uppercases the
    /// hex digits of valid `%hh` escapes; a `%` not followed by two hex digits becomes `%25`; resolves
    /// the dot segments `.` and `..` (also written `%2E`) like a browser does; removes all trailing `/`.
    /// Returns `""` for the root. Case-sensitive, no decoding of other escapes, no `//` collapsing.
    /// Idempotent.
    public static func normalize(path: String) -> String {
        var bytes = Array(path.utf8)
        if let cut = bytes.firstIndex(where: { $0 == UInt8(ascii: "?") || $0 == UInt8(ascii: "#") }) {
            bytes.removeSubrange(cut...)
        }
        guard !bytes.isEmpty else { return "" }

        var result: [UInt8] = []
        result.reserveCapacity(bytes.count + 1)
        if bytes[0] != UInt8(ascii: "/") { result.append(UInt8(ascii: "/")) }

        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == UInt8(ascii: "%") {
                if index + 2 < bytes.count, isHexDigit(bytes[index + 1]), isHexDigit(bytes[index + 2]) {
                    result.append(byte)
                    result.append(uppercaseHex(bytes[index + 1]))
                    result.append(uppercaseHex(bytes[index + 2]))
                    index += 3
                    continue
                }
                result.append(contentsOf: [UInt8(ascii: "%"), UInt8(ascii: "2"), UInt8(ascii: "5")])
            } else if byte < 0x21 || byte > 0x7E || isEncodedPathCharacter(byte) {
                result.append(UInt8(ascii: "%"))
                result.append(hexDigit(byte >> 4))
                result.append(hexDigit(byte & 0x0F))
            } else {
                result.append(byte)
            }
            index += 1
        }

        return resolvingDotSegments(result)
    }

    /// Characters a path may not contain raw: browsers differ in whether they report them encoded.
    private static func isEncodedPathCharacter(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "\""), UInt8(ascii: "<"), UInt8(ascii: ">"), UInt8(ascii: "["), UInt8(ascii: "\\"),
             UInt8(ascii: "]"), UInt8(ascii: "^"), UInt8(ascii: "`"), UInt8(ascii: "{"), UInt8(ascii: "|"),
             UInt8(ascii: "}"):
            true
        default:
            false
        }
    }

    /// `path` starts with "/" and is already encoded. Drops `.` segments, lets `..` remove the segment
    /// before it (at the root it removes nothing), and strips trailing "/".
    private static func resolvingDotSegments(_ path: [UInt8]) -> String {
        let slash = UInt8(ascii: "/")
        var kept: [ArraySlice<UInt8>] = []
        for segment in path.dropFirst().split(separator: slash, omittingEmptySubsequences: false) {
            if isDotSegment(segment) { continue }
            if isDoubleDotSegment(segment) {
                if !kept.isEmpty { kept.removeLast() }
                continue
            }
            kept.append(segment)
        }
        var result: [UInt8] = []
        result.reserveCapacity(path.count)
        for segment in kept {
            result.append(slash)
            result.append(contentsOf: segment)
        }
        while result.last == slash { result.removeLast() }
        return String(decoding: result, as: UTF8.self)
    }

    private static func isDotSegment(_ segment: ArraySlice<UInt8>) -> Bool {
        segment.elementsEqual(".".utf8) || segment.elementsEqual("%2E".utf8)
    }

    private static func isDoubleDotSegment(_ segment: ArraySlice<UInt8>) -> Bool {
        segment.elementsEqual("..".utf8) || segment.elementsEqual(".%2E".utf8)
            || segment.elementsEqual("%2E.".utf8) || segment.elementsEqual("%2E%2E".utf8)
    }

    /// `true` if `path` equals `entryPath` or lies below it on a segment boundary (`/docs` covers
    /// `/docs` and `/docs/a`, not `/docsx`). Both must be normalized; `entryPath` must be non-empty,
    /// otherwise nothing is covered.
    public static func path(_ path: String, isWithin entryPath: String) -> Bool {
        if entryPath.isEmpty { return false }
        if path == entryPath { return true }
        let candidate = path.utf8
        let entry = entryPath.utf8
        guard candidate.count > entry.count, candidate.starts(with: entry) else { return false }
        return candidate[candidate.index(candidate.startIndex, offsetBy: entry.count)] == UInt8(ascii: "/")
    }

    /// Normalized host plus whether it is an IP literal (IP literals never suffix-match).
    static func normalized(_ host: String) -> (host: String, isIPAddress: Bool)? {
        let bytes = Array(host.utf8)
        guard !bytes.isEmpty, bytes.count <= 255 else { return nil }

        if bytes[0] == UInt8(ascii: "[") {
            guard bytes.count >= 4, bytes[bytes.count - 1] == UInt8(ascii: "]") else { return nil }
            return normalizedIPv6(bytes[1..<(bytes.count - 1)]).map { ($0, true) }
        }
        if bytes.contains(UInt8(ascii: ":")) {
            return normalizedIPv6(bytes[...]).map { ($0, true) }
        }

        var lower: [UInt8] = []
        lower.reserveCapacity(bytes.count)
        for byte in bytes {
            if byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z") {
                lower.append(byte + 0x20)
            } else if isLowercaseLetter(byte) || isDigit(byte) || byte == UInt8(ascii: "-")
                        || byte == UInt8(ascii: "_") || byte == UInt8(ascii: ".") {
                lower.append(byte)
            } else {
                return nil
            }
        }
        if lower.last == UInt8(ascii: ".") { lower.removeLast() }
        guard !lower.isEmpty, lower.count <= maximumHostLength else { return nil }

        let labels = lower.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        guard labels.allSatisfy({ !$0.isEmpty && $0.count <= maximumLabelLength }) else { return nil }

        if let last = labels.last, last.allSatisfy(isDigit) {
            return isIPv4(labels) ? (String(decoding: lower, as: UTF8.self), true) : nil
        }

        var name = lower[...]
        let wwwPrefix = Array("www.".utf8)
        let dot = UInt8(ascii: ".")
        while name.starts(with: wwwPrefix), name.dropFirst(wwwPrefix.count).contains(dot) {
            name = name.dropFirst(wwwPrefix.count)
        }
        return (String(decoding: name, as: UTF8.self), false)
    }

    private static func isDigit(_ byte: UInt8) -> Bool {
        byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9")
    }

    private static func isLowercaseLetter(_ byte: UInt8) -> Bool {
        byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z")
    }

    private static func uppercaseHex(_ byte: UInt8) -> UInt8 {
        byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "f") ? byte - 0x20 : byte
    }

    /// Uppercase hex digit for a nibble (0...15).
    private static func hexDigit(_ nibble: UInt8) -> UInt8 {
        nibble < 10 ? UInt8(ascii: "0") + nibble : UInt8(ascii: "A") + nibble - 10
    }

    private static func isHexDigit(_ byte: UInt8) -> Bool {
        isDigit(byte)
            || (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "f"))
            || (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "F"))
    }

    /// Lowercased IPv6 literal without brackets, or `nil`.
    private static func normalizedIPv6(_ bytes: ArraySlice<UInt8>) -> String? {
        guard (2...45).contains(bytes.count) else { return nil }
        var lower: [UInt8] = []
        lower.reserveCapacity(bytes.count)
        var colons = 0
        for byte in bytes {
            guard isHexDigit(byte) || byte == UInt8(ascii: ".") || byte == UInt8(ascii: ":") else { return nil }
            if byte == UInt8(ascii: ":") { colons += 1 }
            lower.append(byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "F") ? byte + 0x20 : byte)
        }
        guard (2...7).contains(colons) else { return nil }

        var doubleColons = 0
        var index = 0
        while index + 1 < lower.count {
            if lower[index] == UInt8(ascii: ":") && lower[index + 1] == UInt8(ascii: ":") {
                if index + 2 < lower.count && lower[index + 2] == UInt8(ascii: ":") { return nil }
                doubleColons += 1
                index += 2
            } else {
                index += 1
            }
        }
        guard doubleColons <= 1 else { return nil }
        return String(decoding: lower, as: UTF8.self)
    }

    /// `true` for exactly four labels of 1...3 decimal digits, value at most 255, no leading zero.
    private static func isIPv4(_ labels: [ArraySlice<UInt8>]) -> Bool {
        guard labels.count == 4 else { return false }
        for label in labels {
            guard (1...3).contains(label.count), label.allSatisfy(isDigit) else { return false }
            if label.count > 1 && label.first == UInt8(ascii: "0") { return false }
            var value = 0
            for digit in label {
                value = value * 10 + Int(digit - UInt8(ascii: "0"))
            }
            guard value <= 255 else { return false }
        }
        return true
    }
}
