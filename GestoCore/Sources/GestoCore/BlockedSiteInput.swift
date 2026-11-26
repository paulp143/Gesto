/// Why `BlockedSiteInput.parse` rejected an input.
public enum BlockedSiteInputError: Error, Equatable, Sendable {
    /// Only whitespace.
    case empty
    /// A scheme other than http/https (ftp://, file://, mailto:, javascript:, about:, chrome://).
    case unsupportedScheme
    /// Host does not normalize, bad port, inner whitespace or control characters, "https:host".
    case invalidAddress
    /// Input longer than `BlockedSiteInput.maximumInputLength` bytes, or normalized path longer than
    /// `BlockedSite.maximumPathLength`.
    case tooLong
}

/// Parses what the user types or pastes into the "add website" field. Pure Swift on UTF-8 bytes (no
/// Foundation): `URL` parsing treats scheme-less input inconsistently and accepts far too much.
public enum BlockedSiteInput {
    public static let maximumInputLength = 4096

    /// Domain or URL typed or pasted by the user → normalized `BlockedSite`. A non-empty path (other
    /// than "/") gives a link, else a domain. Scheme, userinfo, port, query and fragment are discarded.
    ///
    /// Accepted: `example.com`, `www.example.com`, `https://example.com/docs?x=1#top`, `//example.com`,
    /// `localhost:3000`, `[::1]:8080`. Only `http` and `https` schemes are allowed.
    public static func parse(_ text: String) -> Result<BlockedSite, BlockedSiteInputError> {
        let all = Array(text.utf8)
        var start = all.startIndex
        var end = all.endIndex
        while start < end, isWhitespace(all[start]) { start += 1 }
        while end > start, isWhitespace(all[end - 1]) { end -= 1 }
        let bytes = all[start..<end]

        if bytes.isEmpty { return .failure(.empty) }
        if bytes.count > maximumInputLength { return .failure(.tooLong) }
        if bytes.contains(where: { $0 <= 0x20 || $0 == 0x7F }) { return .failure(.invalidAddress) }

        let rest: ArraySlice<UInt8>
        if let separator = schemeSeparator(in: bytes), isSchemeToken(bytes[..<separator], allowDot: true) {
            guard isHTTPScheme(bytes[..<separator]) else { return .failure(.unsupportedScheme) }
            rest = bytes[bytes.index(separator, offsetBy: 3)...]
        } else if bytes.starts(with: [slash, slash]) {
            rest = bytes.dropFirst(2)
        } else if let colon = bytes.firstIndex(of: colonByte),
                  isSchemeToken(bytes[..<colon], allowDot: false),
                  !isPortLike(bytes[bytes.index(after: colon)...]) {
            // "https:example.com" is a typo, any other scheme ("mailto:", "javascript:") is not a website.
            return .failure(isHTTPScheme(bytes[..<colon]) ? .invalidAddress : .unsupportedScheme)
        } else {
            rest = bytes
        }

        let authorityEnd = rest.firstIndex(where: { $0 == slash || $0 == questionMark || $0 == hash }) ?? rest.endIndex
        var authority = rest[..<authorityEnd]
        let remainder = rest[authorityEnd...]

        if let at = authority.lastIndex(of: atSign) {
            authority = authority[authority.index(after: at)...]
        }

        let hostBytes: ArraySlice<UInt8>
        if authority.first == openBracket {
            guard let close = authority.firstIndex(of: closeBracket) else { return .failure(.invalidAddress) }
            hostBytes = authority[...close]
            let tail = authority[authority.index(after: close)...]
            if !tail.isEmpty {
                guard tail.first == colonByte, isPort(tail.dropFirst()) else { return .failure(.invalidAddress) }
            }
        } else if authority.reduce(0, { $0 + ($1 == colonByte ? 1 : 0) }) == 1, let colon = authority.firstIndex(of: colonByte) {
            hostBytes = authority[..<colon]
            guard isPort(authority[authority.index(after: colon)...]) else { return .failure(.invalidAddress) }
        } else {
            // No port, or two or more colons: a bare IPv6 literal.
            hostBytes = authority
        }

        let host = String(decoding: hostBytes, as: UTF8.self)
        guard DisabledSites.normalize(host: host) != nil else { return .failure(.invalidAddress) }

        let pathEnd = remainder.firstIndex(where: { $0 == questionMark || $0 == hash }) ?? remainder.endIndex
        let path = String(decoding: remainder[..<pathEnd], as: UTF8.self)
        guard let site = BlockedSite(host: host, path: path) else { return .failure(.tooLong) }
        return .success(site)
    }

    private static let slash = UInt8(ascii: "/")
    private static let colonByte = UInt8(ascii: ":")
    private static let questionMark = UInt8(ascii: "?")
    private static let hash = UInt8(ascii: "#")
    private static let atSign = UInt8(ascii: "@")
    private static let openBracket = UInt8(ascii: "[")
    private static let closeBracket = UInt8(ascii: "]")

    private static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D
    }

    private static func isDigit(_ byte: UInt8) -> Bool {
        byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9")
    }

    private static func isAlpha(_ byte: UInt8) -> Bool {
        (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "z")) || (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z"))
    }

    /// Index of the first `:` that is followed by `//`.
    private static func schemeSeparator(in bytes: ArraySlice<UInt8>) -> Int? {
        var index = bytes.startIndex
        while index + 2 < bytes.endIndex {
            if bytes[index] == colonByte, bytes[index + 1] == slash, bytes[index + 2] == slash { return index }
            index += 1
        }
        return nil
    }

    /// `ALPHA *(ALPHA / DIGIT / "+" / "-" / ".")`. `allowDot` is off when no `//` follows, so that
    /// `example.com:80x` is a bad port and not a scheme called "example.com".
    private static func isSchemeToken(_ token: ArraySlice<UInt8>, allowDot: Bool) -> Bool {
        guard let first = token.first, isAlpha(first) else { return false }
        return token.dropFirst().allSatisfy {
            isAlpha($0) || isDigit($0) || $0 == UInt8(ascii: "+") || $0 == UInt8(ascii: "-")
                || (allowDot && $0 == UInt8(ascii: "."))
        }
    }

    private static func isHTTPScheme(_ token: ArraySlice<UInt8>) -> Bool {
        let lower = token.map { $0 >= UInt8(ascii: "A") && $0 <= UInt8(ascii: "Z") ? $0 + 0x20 : $0 }
        return lower == Array("http".utf8) || lower == Array("https".utf8)
    }

    /// 0...5 decimal digits.
    private static func isPort(_ digits: ArraySlice<UInt8>) -> Bool {
        digits.count <= 5 && digits.allSatisfy(isDigit)
    }

    /// Digits up to the end or up to `/`, `?` or `#`: the text after a `:` is a port, so the `:` does not
    /// end a scheme.
    private static func isPortLike(_ tail: ArraySlice<UInt8>) -> Bool {
        let end = tail.firstIndex(where: { $0 == slash || $0 == questionMark || $0 == hash }) ?? tail.endIndex
        return tail[..<end].allSatisfy(isDigit)
    }
}
