import AppKit
import GestoCore

/// Shows the search menu as a native `NSMenu` at the pointer (issue #229). macOS draws the menu, so it
/// follows the system appearance, including Liquid Glass on macOS 26, and handles the mouse, the keyboard
/// and Escape itself. The menu never sees the selected text; it only lists the entries.
@MainActor
enum SearchMenuNativeMenu {
    /// One item per entry, in the content's order. Choosing an item calls `choose` with that entry and the query.
    static func makeMenu(
        for content: SearchMenuContent,
        choose: @escaping @MainActor (SearchMenuSelection) -> Void
    ) -> NSMenu {
        let menu = NSMenu(title: Localization.text(de: "Such-Menü", en: "Search Menu"))
        menu.autoenablesItems = false
        for entry in content.entries {
            let target = SearchMenuItemTarget(
                selection: SearchMenuSelection(entry: entry, query: content.query),
                handler: choose
            )
            let item = NSMenuItem(title: entry.title, action: #selector(SearchMenuItemTarget.chosen(_:)), keyEquivalent: "")
            item.target = target
            // `NSMenuItem.target` is weak; the represented object keeps the target alive while the menu exists.
            item.representedObject = target
            menu.addItem(item)
        }
        return menu
    }

    /// Opens the menu with its top-left corner at the pointer `anchor` (GesturePoint, y down). Returns when the
    /// menu closed; a chosen item has already been handed to `choose` by then.
    static func present(
        _ content: SearchMenuContent,
        at anchor: GesturePoint,
        choose: @escaping @MainActor (SearchMenuSelection) -> Void
    ) {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let location = OverlayGeometry.appKitPoint(anchor, primaryScreenHeight: primaryHeight)
        makeMenu(for: content, choose: choose).popUp(positioning: nil, at: location, in: nil)
    }
}

/// Target of one search menu item. Holds the selection it stands for.
@MainActor
final class SearchMenuItemTarget: NSObject {
    private let selection: SearchMenuSelection
    private let handler: @MainActor (SearchMenuSelection) -> Void

    init(selection: SearchMenuSelection, handler: @escaping @MainActor (SearchMenuSelection) -> Void) {
        self.selection = selection
        self.handler = handler
    }

    @objc func chosen(_ sender: NSMenuItem) {
        handler(selection)
    }
}
