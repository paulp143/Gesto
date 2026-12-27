/// Maps SF Symbol names from profiles to freedesktop / Adwaita symbolic icon names (issue #322).
/// A name without an entry shows no icon: the menu still works.
public enum LinuxFunctionMenuIcons {
    /// SF Symbol name → GTK icon name.
    static let table: [String: String] = [
        "macwindow.badge.plus": "window-new-symbolic",
        "plus.square.on.square": "tab-new-symbolic",
        "eye.slash": "view-conceal-symbolic",
        "arrow.uturn.backward": "edit-undo-symbolic",
        "arrow.clockwise": "view-refresh-symbolic",
        "star": "starred-symbolic",
        "book": "bookmark-new-symbolic",
        "clock": "document-open-recent-symbolic",
        "arrow.down.circle": "folder-download-symbolic",
        "hammer": "applications-engineering-symbolic",
        "command": "system-run-symbolic",
        "magnifyingglass": "system-search-symbolic",
        "doc.badge.plus": "document-new-symbolic",
        "doc.text.magnifyingglass": "edit-find-symbolic",
        "sidebar.left": "sidebar-show-symbolic",
        "arrow.right.to.line": "go-jump-symbolic",
        "xmark": "window-close-symbolic",
        "chevron.left": "go-previous-symbolic",
        "chevron.right": "go-next-symbolic",
        "folder.badge.plus": "folder-new-symbolic",
        "info.circle": "dialog-information-symbolic",
        "eye": "view-reveal-symbolic",
        "folder": "folder-symbolic",
        "checkmark.circle": "edit-select-all-symbolic",
        "envelope": "mail-unread-symbolic",
        "square.and.pencil": "mail-message-new-symbolic",
        "arrowshape.turn.up.left": "mail-reply-sender-symbolic",
        "arrowshape.turn.up.left.2": "mail-reply-all-symbolic",
        "arrowshape.turn.up.right": "mail-forward-symbolic",
        "trash": "user-trash-symbolic",
        "doc.on.doc": "edit-copy-symbolic",
        "doc.on.clipboard": "edit-paste-symbolic",
        "scissors": "edit-cut-symbolic",
        "terminal": "utilities-terminal-symbolic",
        "printer": "printer-symbolic",
        "house": "go-home-symbolic",
        "rectangle.bottomthird.inset.filled": "view-dual-symbolic",
    ]

    /// The GTK icon name for an SF Symbol name; `nil` for names without a mapping.
    public static func gtkIconName(forSymbol name: String) -> String? {
        table[name]
    }
}
