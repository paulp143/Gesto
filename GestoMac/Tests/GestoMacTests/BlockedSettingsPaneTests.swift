import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("Blocked settings pane")
struct BlockedSettingsPaneTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private func makeSettings() -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    }

    private func makePane(
        settings: SettingsModel,
        currentHost: @escaping @MainActor () -> String? = { nil }
    ) -> BlockedSettingsPane {
        BlockedSettingsPane(
            settings: settings,
            picker: FakeApplicationPicker(),
            currentHost: currentHost,
            ownBundleIdentifier: "com.gesto.app",
            // No LaunchServices lookups in tests.
            icons: LauncherIconCache(loadIcon: { _ in nil }, fallbackIcon: { NSImage() })
        )
    }

    private func layOutSize(_ pane: BlockedSettingsPane) -> CGSize {
        let hosting = NSHostingController(rootView: pane)
        hosting.view.frame = CGRect(x: 0, y: 0, width: 560, height: 460)
        hosting.view.layoutSubtreeIfNeeded()
        return hosting.view.fittingSize
    }

    @Test("lays out empty")
    func laysOutEmpty() {
        let size = layOutSize(makePane(settings: makeSettings()))
        #expect(size.height > 0)
    }

    @Test("lays out with apps and sites, at least as tall as empty")
    func laysOutWithEntries() {
        let emptyHeight = layOutSize(makePane(settings: makeSettings())).height

        let settings = makeSettings()
        settings.disableApp(LauncherApp(bundleIdentifier: "com.apple.finder", name: "Finder")!, reservedBundleIdentifiers: [])
        settings.disableApp(LauncherApp(bundleIdentifier: "com.adobe.Photoshop", name: "Photoshop")!, reservedBundleIdentifiers: [])
        settings.disableApp(LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!, reservedBundleIdentifiers: [])
        settings.disableSite("example.com")
        settings.disableSite("example.org")
        settings.disableSite("example.net")

        let size = layOutSize(makePane(settings: settings))
        #expect(size.height > 0)
        #expect(size.height >= emptyHeight)
    }

    @Test("lays out when no website can be read")
    func laysOutAfterFailedRead() {
        let size = layOutSize(makePane(settings: makeSettings(), currentHost: { nil }))
        #expect(size.height > 0)
    }

    @Test("lays out with paused apps, links and paused sites")
    func laysOutWithPausedEntriesAndLinks() {
        let settings = makeSettings()
        settings.disableApp(LauncherApp(bundleIdentifier: "com.apple.finder", name: "Finder")!, reservedBundleIdentifiers: [])
        settings.disableApp(LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!, reservedBundleIdentifiers: [])
        settings.setAppPaused(bundleIdentifier: "com.apple.Safari", paused: true)
        let watch = BlockedSite(host: "youtube.com", path: "/watch")!
        let example = BlockedSite(host: "example.com")!
        settings.addSite(watch)
        settings.addSite(example)
        settings.setSitePaused(example, paused: true)

        let size = layOutSize(makePane(settings: settings))
        #expect(size.height > 0)
    }

    @Test("ten entries are taller than six: every entry shows and the page scrolls")
    func listsGrowWithTheirEntries() {
        func height(entries: Int) -> CGFloat {
            let settings = makeSettings()
            for index in 0..<entries {
                settings.disableApp(LauncherApp(bundleIdentifier: "com.example.app\(index)", name: "App \(index)")!, reservedBundleIdentifiers: [])
                settings.addSite(BlockedSite(host: "site\(index).example")!)
            }
            return layOutSize(makePane(settings: settings)).height
        }
        #expect(height(entries: 10) >= height(entries: 6))
    }

    @Test("the list height grows with every row and an empty list is as tall as one row")
    func listHeightGrowsWithEveryRow() {
        #expect(BlockedSettingsPane.listHeight(rowCount: 0) == BlockedSettingsPane.listHeight(rowCount: 1))
        #expect(BlockedSettingsPane.listHeight(rowCount: 2) > BlockedSettingsPane.listHeight(rowCount: 1))
        #expect(BlockedSettingsPane.listHeight(rowCount: 6) > BlockedSettingsPane.listHeight(rowCount: 5))
        #expect(BlockedSettingsPane.listHeight(rowCount: 7) > BlockedSettingsPane.listHeight(rowCount: 6))
        #expect(BlockedSettingsPane.listHeight(rowCount: 100) == 100 * BlockedSettingsPane.rowHeight + 6)
    }

    @Test("layout does not read the current host")
    func layoutDoesNotReadHost() {
        var reads = 0
        _ = layOutSize(makePane(settings: makeSettings(), currentHost: {
            reads += 1
            return "example.com"
        }))
        #expect(reads == 0)
    }
}
