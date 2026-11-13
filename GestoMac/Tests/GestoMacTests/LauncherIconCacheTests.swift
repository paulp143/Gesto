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
        let missing: Set<String>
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

    @Test func anUnresolvableAppGetsTheFallbackAndIsLookedUpOnce() {
        let loader = Loader(missing: ["gone"])
        let cache = loader.cache()
        cache.update(for: MenuSlots([.up: app("gone")]))
        let first = cache.icon(for: app("gone"))
        let second = cache.icon(for: app("gone"))
        #expect(!first.isAvailable)
        #expect(first.image === loader.fallback)
        #expect(second.image === loader.fallback)
        #expect(loader.loads == ["gone"])
        #expect(loader.fallbackLoads == 1)
    }

    @Test func aMissLoadsLazilyOnceAndCaches() {
        let loader = Loader()
        let cache = loader.cache()
        _ = cache.icon(for: app("lazy"))
        _ = cache.icon(for: app("lazy"))
        #expect(loader.loads == ["lazy"])
    }
}
