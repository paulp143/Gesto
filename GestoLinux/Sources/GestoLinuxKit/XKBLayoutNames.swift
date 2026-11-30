/// Pure parsers for the active XKB layout (issue #170). Only the first layout counts: tracking the
/// current group of a multi-layout setup would need libxcb-xkb, which v1 leaves out.
public enum XKBLayoutNames {
    /// `_XKB_RULES_NAMES` bytes "rules\0model\0layout\0variant\0options\0" → layouts of the third
    /// field split on ",", trimmed, empty entries dropped. Missing field → [].
    public static func layouts(fromRulesNames bytes: [UInt8]) -> [String] {
        let fields = bytes.split(separator: 0, omittingEmptySubsequences: false)
        guard fields.count > 2 else { return [] }
        return splitList(String(decoding: fields[2], as: UTF8.self))
    }

    /// `/etc/default/keyboard` text → first entry of `XKBLAYOUT=` (quotes stripped, split on ",").
    /// `nil` if absent or empty. Lines starting with "#" are ignored.
    public static func layout(fromDefaultKeyboardFile text: String) -> String? {
        for rawLine in text.split(separator: "\n") {
            let line = trimmed(rawLine)
            guard !line.hasPrefix("#"), line.hasPrefix("XKBLAYOUT=") else { continue }
            let value = line.dropFirst("XKBLAYOUT=".count).filter { $0 != "\"" && $0 != "'" }
            return splitList(value).first
        }
        return nil
    }

    /// Override ("us" or "de", from GESTO_KEYBOARD_LAYOUT) > X11 first layout > system default > .us.
    /// An override other than "us"/"de" is ignored.
    public static func resolve(override: String?, x11Layout: String?, systemDefault: String?) -> LinuxKeyboardLayout {
        if let override {
            switch trimmed(Substring(override)).lowercased() {
            case "us": return .us
            case "de": return .german
            default: break
            }
        }
        for candidate in [x11Layout, systemDefault] {
            if let candidate, !trimmed(Substring(candidate)).isEmpty {
                return LinuxKeyboardLayout(xkbLayoutName: candidate)
            }
        }
        return .us
    }

    private static func splitList<S: StringProtocol>(_ text: S) -> [String] {
        text.split(separator: ",").map { trimmed($0) }.filter { !$0.isEmpty }
    }

    private static func trimmed<S: StringProtocol>(_ text: S) -> String {
        String(text.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }
}
