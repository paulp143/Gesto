import AppKit
import GestoCore
import Testing

@MainActor
@Suite("LauncherIconCache")
struct LauncherIconCacheTests {
    private func app(_ id: String) -> LauncherApp { LauncherApp(bundleIdentifier: id, name: id)! }

    /// Counts loads per identifier. Identifiers in `missing` cannot be resolved.
    @MainActor
    private final class Loader {
        var loads: [String] = []
        var fallbackLoads = 0
        var missing: Set<String>
        let known = NSImage(size: NSSize(width: 1, height: 1))
        let fallback = NSImage(size: NSSize(width: 2, height: 2))
        init(missing: Set<String> = []) { self.missing = missing }
        func cache() -> LauncherIconCache {
            LauncherIconCache(
                loadIcon: { id in self.loads.append(id); return self.missing.contains(id) ? nil : self.known },
                fallbackIcon: { self.fallbackLoads += 1; return self.fallback }
            )
        }
    }

    @Test func updateLoadsEachNewIdentifierOnce() {
        let loader = Loader()
        let cache = loader.cache()
        cache.update(for: MenuSlots([.up: app("a"), .down: app("b"), .left: app("a")]))
        #expect(loader.loads.sorted() == ["a", "b"])
    }

    @Test func aRepeatedUpdateDoesNotReload() {
        let loader = Loader()
        let cache = loader.cache()
        let apps = MenuSlots([.up: app("a")])
        cache.update(for: apps)
        cache.update(for: apps)
        #expect(loader.loads == ["a"])
    }

    @Test func aRemovedIdentifierIsDroppedAndReloadsWhenAddedAgain() {
        let loader = Loader()
        let cache = loader.cache()
        cache.update(for: MenuSlots([.up: app("a")]))
        cache.update(for: MenuSlots([.up: app("b")]))
        cache.update(for: MenuSlots([.up: app("a")]))
        #expect(loader.loads == ["a", "b", "a"])
    }

    @Test func aCachedIconIsAvailable() {
        let loader = Loader()
        let cache = loader.cache()
        cache.update(for: MenuSlots([.up: app("a")]))
        let icon = cache.icon(for: app("a"))
        #expect(icon.isAvailable)
        #expect(icon.image === loader.known)
        #expect(loader.loads == ["a"])
    }

    @Test func anUnresolvableAppGetsTheFallbackAndIsLookedUpAgainNextTime() {
        let loader = Loader(missing: ["gone"])
        let cache = loader.cache()
        cache.update(for: MenuSlots([.up: app("gone")]))
        let first = cache.icon(for: app("gone"))
        let second = cache.icon(for: app("gone"))
        #expect(!first.isAvailable)
        #expect(first.image === loader.fallback)
        #expect(second.image === loader.fallback)
        // Not cached: an app installed later must show up without a restart.
        #expect(loader.loads == ["gone", "gone", "gone"])
        // The generic icon itself is loaded once.
        #expect(loader.fallbackLoads == 1)
    }

    @Test func anAppInstalledLaterIsFoundWithoutRestart() {
        let loader = Loader(missing: ["late"])
        let cache = loader.cache()
        #expect(!cache.icon(for: app("late")).isAvailable)
        loader.missing.removeAll()
        let icon = cache.icon(for: app("late"))
        #expect(icon.isAvailable)
        #expect(icon.image === loader.known)
        // Found once, then cached.
        _ = cache.icon(for: app("late"))
        #expect(loader.loads == ["late", "late"])
    }

    @Test func aMissLoadsLazilyOnceAndCaches() {
        let loader = Loader()
        let cache = loader.cache()
        _ = cache.icon(for: app("lazy"))
        _ = cache.icon(for: app("lazy"))
        #expect(loader.loads == ["lazy"])
    }

    @Test func theWorkspaceLoaderFindsTheFinderAtRingSize() throws {
        let image = try #require(LauncherIconCache.workspaceIcon(bundleIdentifier: "com.apple.finder"))
        #expect(Double(image.size.width) == AppMenuRing.standard.iconSize)
        #expect(Double(image.size.height) == AppMenuRing.standard.iconSize)
    }

    @Test func theWorkspaceLoaderReturnsNilForABogusIdentifier() {
        #expect(LauncherIconCache.workspaceIcon(bundleIdentifier: "com.invalid.gesto.nonexistent") == nil)
    }

    @Test func theGenericIconHasRingSize() {
        let image = LauncherIconCache.genericAppIcon()
        #expect(Double(image.size.width) == AppMenuRing.standard.iconSize)
    }
}
