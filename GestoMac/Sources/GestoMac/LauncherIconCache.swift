import AppKit
import GestoCore

/// An icon for the app menu and whether it belongs to the real app.
struct LauncherIcon {
    let image: NSImage
    /// `false` if the app could not be found; `image` is then the generic app icon.
    let isAvailable: Bool
}

/// Keeps the icons of the configured apps, keyed by bundle identifier. Icons are loaded when the
/// settings change and lazily on the first miss when the menu opens, never per event. Faked
/// loaders keep tests off LaunchServices.
@MainActor
final class LauncherIconCache {
    private let loadIcon: @MainActor (String) -> NSImage?
    private let fallbackIcon: @MainActor () -> NSImage
    /// Only icons that were found. An app that cannot be resolved is looked up again on the next
    /// request, so an app that gets installed (or a volume that gets mounted) later shows up
    /// without a restart. Requests happen on settings changes and when the menu opens, never per event.
    private var icons: [String: NSImage] = [:]
    private var cachedFallback: NSImage?

    init(
        loadIcon: @escaping @MainActor (String) -> NSImage? = { LauncherIconCache.workspaceIcon(bundleIdentifier: $0) },
        fallbackIcon: @escaping @MainActor () -> NSImage = { LauncherIconCache.genericAppIcon() }
    ) {
        self.loadIcon = loadIcon
        self.fallbackIcon = fallbackIcon
    }

    /// Loads the icons of new bundle identifiers and drops the ones no slot uses any more. O(8).
    func update(for apps: MenuSlots<LauncherApp>) {
        var wanted: Set<String> = []
        for direction in MenuDirection.allCases {
            if let app = apps[direction] { wanted.insert(app.bundleIdentifier) }
        }
        icons = icons.filter { wanted.contains($0.key) }
        for identifier in wanted where icons[identifier] == nil {
            icons[identifier] = loadIcon(identifier)
        }
    }

    /// The cached icon. A miss loads and caches it; an app that cannot be found gives the generic
    /// icon with `isAvailable == false` and is looked up again next time.
    func icon(for app: LauncherApp) -> LauncherIcon {
        let identifier = app.bundleIdentifier
        if icons[identifier] == nil {
            icons[identifier] = loadIcon(identifier)
        }
        if let image = icons[identifier] {
            return LauncherIcon(image: image, isAvailable: true)
        }
        if cachedFallback == nil { cachedFallback = fallbackIcon() }
        return LauncherIcon(image: cachedFallback ?? NSImage(), isAvailable: false)
    }

    /// The icon of the installed app with `bundleIdentifier`, sized for the ring. `nil` if no app has it.
    static func workspaceIcon(bundleIdentifier: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        let side = AppMenuRing.standard.iconSize
        image.size = NSSize(width: side, height: side)
        return image
    }

    /// The system's generic application icon, sized for the ring.
    static func genericAppIcon() -> NSImage {
        let image = NSWorkspace.shared.icon(for: .application)
        let side = AppMenuRing.standard.iconSize
        image.size = NSSize(width: side, height: side)
        return image
    }
}
