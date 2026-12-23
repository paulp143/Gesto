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

    /// The layout of a GNOME input source such as "de+nodeadkeys"; `nil` for an empty one.
    public static func layoutName(fromInputSource id: String) -> String? {
        let name = id.prefix { $0 != "+" }
        return name.isEmpty ? nil : String(name)
    }

    /// `_XKB_RULES_NAMES` bytes → the variant that belongs to the first layout: the fourth field split on "," with
    /// empty parts kept (so ",nodeadkeys" is the variant of the second layout, not the first), the first part trimmed.
    /// `""` if the field is missing or empty (issue #230).
    public static func firstVariant(fromRulesNames bytes: [UInt8]) -> String {
        let fields = bytes.split(separator: 0, omittingEmptySubsequences: false)
        guard fields.count > 3 else { return "" }
        let parts = String(decoding: fields[3], as: UTF8.self).split(separator: ",", omittingEmptySubsequences: false)
        guard let first = parts.first else { return "" }
        return trimmed(first)
    }

    /// The layout for typing text (issue #230), stricter than `resolve`: a text goes into a search field, so a wrong
    /// guess types the wrong characters. `nil` unless the layout and its variant are known:
    /// `us` without a variant, `de` or `at` without a variant or with `nodeadkeys`. An override "us" or "de" (from
    /// GESTO_KEYBOARD_LAYOUT) wins. The variant comes from `x11Variant`, or from the form `name(variant)` of
    /// the single layout if `x11Variant` is empty. With several layouts the answer is `nil`, because the active group
    /// is not read and the keys could produce the characters of any of them; only the override helps then.
    public static func textLayout(override: String?, x11Layouts: [String], x11Variant: String?) -> LinuxKeyboardLayout? {
        if let override {
            switch trimmed(Substring(override)).lowercased() {
            case "us": return .us
            case "de": return .german
            default: break
            }
        }
        guard x11Layouts.count == 1, let x11Layout = x11Layouts.first else { return nil }
        let name = trimmed(x11Layout.prefix { $0 != "(" }).lowercased()
        var variant = trimmed(Substring(x11Variant ?? "")).lowercased()
        if variant.isEmpty, let open = x11Layout.firstIndex(of: "(") {
            variant = trimmed(x11Layout[x11Layout.index(after: open)...].prefix { $0 != ")" }).lowercased()
        }
        switch (name, variant) {
        case ("us", ""): return .us
        case ("de", ""), ("de", "nodeadkeys"), ("at", ""), ("at", "nodeadkeys"): return .german
        default: return nil
        }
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
