/// One row of an app's function menu (issue #318): title, optional SF Symbol name, shortcut.
public struct FunctionMenuEntry: Hashable, Sendable {
    /// Upper bound for one menu; more entries are ignored with an error (issue #319).
    public static let maximumCount = 20
    /// Longest title in characters; a longer title is cut (issue #322, security review).
    public static let maximumTitleLength = 100
    /// Longest title in unicode scalars, before the character cut.
    static let maximumTitleScalars = 256
    /// Longest icon name in characters.
    static let maximumIconLength = 64

    /// Trimmed, never empty.
    public let title: String
    /// SF Symbol name, trimmed; `nil` if absent or empty.
    public let icon: String?
    public let keys: KeyCombination

    public init(title: String, icon: String?, keys: KeyCombination) {
        self.title = title
        self.icon = icon
        self.keys = keys
    }

    /// The title without control and format characters (NUL, tabs, bidi overrides, line separators), trimmed and cut to
    /// `FunctionMenuEntry.maximumTitleLength`. The title is shown in menus and written into snapshot lines.
    static func sanitizedTitle(_ raw: String) -> String {
        let separators: Set<Unicode.GeneralCategory> = [.lineSeparator, .paragraphSeparator]
        var scalars: [Unicode.Scalar] = []
        for scalar in raw.unicodeScalars {
            // Bounded in scalars as well: combining marks would otherwise make a short title arbitrarily large (review L-c).
            if scalars.count >= maximumTitleScalars { break }
            let category = scalar.properties.generalCategory
            if separators.contains(category) || scalar == "\t" || scalar == "\n" || scalar == "\r" {
                scalars.append(" ")
            } else if category == .control || (category == .format && scalar != "\u{200D}" && scalar != "\u{200C}") {
                continue
            } else {
                scalars.append(scalar)
            }
        }
        let text = String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespacesAndNewlines)
        return String(text.prefix(FunctionMenuEntry.maximumTitleLength))
    }

    /// The shortcut as a custom action; what the performer sends.
    public var action: CustomAction { CustomAction(title: title, keys: keys) }
}
