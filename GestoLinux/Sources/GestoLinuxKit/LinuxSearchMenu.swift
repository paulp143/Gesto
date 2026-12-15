import GestoAgentProtocol
import GestoCore

/// The search menu on Linux (issue #230): which rows it shows and the texts around it. The settings are the
/// ones of macOS (`SearchMenuEntry`); Linux shows the Finder entry as „Dateien" (Nautilus) and hides Spotlight,
/// which has no counterpart here.
public enum LinuxSearchMenu {
    /// The title of the fixed Finder entry on Linux.
    public static var filesTitle: String { Localization.text(de: "Dateien", en: "Files") }
    /// How long the hints below stay in the HUD.
    public static let hintMilliseconds = 2500
    public static var notTypableHint: String {
        Localization.text(
            de: "Such-Menü: Text lässt sich mit dieser Tastaturbelegung nicht eintippen",
            en: "Search menu: this keyboard layout cannot type the text"
        )
    }
    public static var filesNotReadyHint: String {
        Localization.text(
            de: "Such-Menü: „Dateien“ war nicht bereit, nichts eingetippt",
            en: "Search menu: “Files” was not ready, nothing typed"
        )
    }
    public static var releaseModifiersHint: String {
        Localization.text(
            de: "Such-Menü: Bitte Umschalt-, Strg-, Alt- und AltGr-Taste loslassen",
            en: "Search menu: please release the Shift, Ctrl, Alt and AltGr keys"
        )
    }
    public static var openFailedHint: String {
        Localization.text(
            de: "Such-Menü: Suche konnte nicht geöffnet werden",
            en: "Search menu: the search could not be opened"
        )
    }

    /// The `search-menu-open` line must stay below the line limit of the wire format (16 KiB); 15 KiB leaves room
    /// for the kind word and the separators. 16 templates of up to 2048 characters would not fit otherwise.
    public static let maximumEncodedBytes = 15 * 1024

    /// `false` for Spotlight: there is no counterpart on Linux, so it is hidden and ignored (the entry stays in
    /// the settings file, so the list is the same on both systems).
    public static func isAvailable(_ entry: SearchMenuEntry) -> Bool {
        switch entry.target {
        case .web, .finder: true
        case .spotlight: false
        }
    }

    /// The title shown for `entry`: „Dateien" for the Finder entry, otherwise the entry's own title.
    public static func title(for entry: SearchMenuEntry) -> String {
        switch entry.target {
        case .finder: filesTitle
        case .web, .spotlight: entry.title
        }
    }

    /// The rows for the enabled, available entries in list order. At most `SearchMenuItem.maximumCount`, and the
    /// list stops before the encoded message would exceed `maximumEncodedBytes`.
    public static func items(for settings: GestoSettings) -> [SearchMenuItem] {
        var items: [SearchMenuItem] = []
        for entry in settings.enabledSearchMenuEntries where isAvailable(entry) {
            guard items.count < SearchMenuItem.maximumCount else { break }
            let item: SearchMenuItem
            switch entry.target {
            case .web(let engine): item = SearchMenuItem(title: entry.title, kind: .web(urlTemplate: engine.urlTemplate))
            case .finder: item = SearchMenuItem(title: filesTitle, kind: .files)
            case .spotlight: continue
            }
            guard AgentWireFormat.encode(.searchMenuOpen(items + [item])).utf8.count <= maximumEncodedBytes else { break }
            items.append(item)
        }
        return items
    }
}
