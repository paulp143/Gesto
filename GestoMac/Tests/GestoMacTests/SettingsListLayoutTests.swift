import AppKit
import GestoCore
import SwiftUI
import Testing

/// The lists in the "Such-Menü" and "Gesperrt" tabs show every row, so only the page around them scrolls.
/// Measured on the laid-out table: a row height that no longer fits the row content must fail here.
@MainActor
@Suite("Settings list layout")
struct SettingsListLayoutTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private func descendants<T: NSView>(of view: NSView, as type: T.Type) -> [T] {
        view.subviews.flatMap { sub in (sub as? T).map { [$0] + descendants(of: sub, as: type) } ?? descendants(of: sub, as: type) }
    }

    /// Lays the pane out in a window that is never shown and returns its tables. SwiftUI fills them over
    /// several turns of the run loop, so this waits until `isFilled` holds, at most five seconds.
    private func tables(
        in pane: some View, until isFilled: ([NSTableView]) -> Bool
    ) -> (window: NSWindow, tables: [NSTableView]) {
        let host = NSHostingView(rootView: pane.environment(\.isSettingsPaneActive, true))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: SettingsView.detailWidth, height: SettingsView.windowHeight),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let deadline = Date(timeIntervalSinceNow: 5)
        while !isFilled(descendants(of: host, as: NSTableView.self)), Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
            host.layoutSubtreeIfNeeded()
        }
        // One more turn: the row heights follow the rows.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        host.layoutSubtreeIfNeeded()
        return (window, descendants(of: host, as: NSTableView.self))
    }

    private func expectEveryRowVisible(_ table: NSTableView, rows: Int) throws {
        let clip = try #require(table.enclosingScrollView?.contentView)
        #expect(table.numberOfRows == rows)
        let last = table.rect(ofRow: table.numberOfRows - 1)
        #expect(last.maxY <= clip.bounds.height + 0.5, "rows end at \(last.maxY), row \(last.height), visible \(clip.bounds.height), table \(table.frame.height)")
        #expect(clip.bounds.height - last.maxY < last.height, "empty space below the last row")
    }

    @Test func searchMenuShowsEveryEntry() throws {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let laidOut = tables(
            in: SearchMenuSettingsPane(settings: settings, defaults: .globalDefaults),
            until: { $0.map(\.numberOfRows) == [8] }
        )
        try expectEveryRowVisible(try #require(laidOut.tables.first), rows: 8)
    }

    @Test func blockedListsShowEveryEntry() throws {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        for index in 0..<12 {
            settings.disableApp(LauncherApp(bundleIdentifier: "com.example.app\(index)", name: "App \(index)")!, reservedBundleIdentifiers: [])
            settings.addSite(BlockedSite(host: "site\(index).example")!)
        }
        let laidOut = tables(in: BlockedSettingsPane(
            settings: settings, picker: FakeApplicationPicker(), currentHost: { nil }, ownBundleIdentifier: nil,
            icons: LauncherIconCache(loadIcon: { _ in nil }, fallbackIcon: { NSImage() })
        ), until: { $0.map(\.numberOfRows) == [12, 12] })
        #expect(laidOut.tables.count == 2)
        for table in laidOut.tables { try expectEveryRowVisible(table, rows: 12) }
    }

    /// A wheel turn over a list goes on to the page: the list has nothing to scroll and must not swallow it.
    /// The hand-over is checked, not the page's position: a window that is never shown does not scroll.
    @Test func wheelOverAListReachesThePage() throws {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        for index in 0..<30 { settings.addSite(BlockedSite(host: "site\(index).example")!) }
        let laidOut = tables(in: BlockedSettingsPane(
            settings: settings, picker: FakeApplicationPicker(), currentHost: { nil }, ownBundleIdentifier: nil,
            icons: LauncherIconCache(loadIcon: { _ in nil }, fallbackIcon: { NSImage() })
        ), until: { $0.last?.numberOfRows == 30 })
        let list = try #require(laidOut.tables.last?.enclosingScrollView)
        let next = WheelSpy()
        let original = list.nextResponder
        list.nextResponder = next
        defer { list.nextResponder = original }
        let event = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -80, wheel2: 0, wheel3: 0))
        list.scrollWheel(with: try #require(NSEvent(cgEvent: event)))
        #expect(next.count == 1)
    }
}

/// Counts the wheel events a view hands to its next responder.
@MainActor
private final class WheelSpy: NSResponder {
    private(set) var count = 0

    override func scrollWheel(with event: NSEvent) {
        count += 1
    }
}
