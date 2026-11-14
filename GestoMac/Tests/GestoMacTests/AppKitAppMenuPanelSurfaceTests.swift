import AppKit
import GestoCore
import Testing

/// Identifiers of apps that cannot be found; a test removes them to "install" the app.
@MainActor
private final class MissingApps {
    var ids: Set<String>
    init(_ ids: Set<String>) { self.ids = ids }
}

@MainActor
@Suite("AppKit app menu panel surface")
struct AppKitAppMenuPanelSurfaceTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private let center = GesturePoint(x: 600, y: 400, timestamp: 0)
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!
    private let mail = LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail")!

    /// An icon cache that loads a distinct 1×1 image per known identifier; "gone" cannot be found.
    private func cache() -> LauncherIconCache {
        LauncherIconCache(
            loadIcon: { $0 == "gone" ? nil : NSImage(size: NSSize(width: 1, height: 1)) },
            fallbackIcon: { NSImage(size: NSSize(width: 2, height: 2)) }
        )
    }

    @Test func createsNothingBeforeTheFirstShow() {
        #expect(AppKitAppMenuPanelSurface(icons: cache()).panel == nil)
    }

    @Test func hidingWhileIdleIsSafe() {
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        surface.hide()
        #expect(surface.panel == nil)
    }

    @Test func showCreatesAClickThroughPanelOfTheRingSize() throws {
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        surface.show(MenuSlots([.up: safari]), at: center)
        let panel = try #require(surface.panel)
        #expect(panel.ignoresMouseEvents)
        #expect(panel.animationBehavior == .none)
        #expect(!panel.canBecomeKey)
        #expect(panel.frame.size == CGSize(width: 224, height: 224))
        #expect(abs(panel.frame.midX - 600) <= 1)
        surface.hide()
        #expect(!panel.isVisible)
    }

    @Test func theSamePanelIsReusedAcrossShows() throws {
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        surface.show(MenuSlots([.up: safari]), at: center)
        let first = try #require(surface.panel)
        surface.hide()
        surface.show(MenuSlots([.up: safari]), at: center)
        #expect(surface.panel === first)
        surface.hide()
    }

    @Test func emptySlotsAreHiddenAndOccupiedOnesVisible() {
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        surface.show(MenuSlots([.up: safari, .left: mail]), at: center)
        for direction in MenuDirection.allCases {
            let view = surface.iconViews[direction.slotIndex]
            let occupied = direction == .up || direction == .left
            #expect(view.isHidden == !occupied, "\(direction)")
            #expect((view.image != nil) == occupied, "\(direction)")
        }
        surface.hide()
    }

    @Test func iconViewsSitAtTheLayoutFrames() {
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        surface.show(MenuSlots([.up: safari]), at: center)
        for direction in MenuDirection.allCases {
            #expect(surface.iconViews[direction.slotIndex].frame == AppMenuPanelLayout.iconFrame(for: direction))
        }
        surface.hide()
    }

    @Test func anUnavailableAppIsDrawnDimmed() {
        let gone = LauncherApp(bundleIdentifier: "gone", name: "Gone")!
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        surface.show(MenuSlots([.up: safari, .down: gone]), at: center)
        #expect(surface.iconViews[MenuDirection.up.slotIndex].alphaValue == 1)
        #expect(surface.iconViews[MenuDirection.down.slotIndex].alphaValue == AppKitAppMenuPanelSurface.unavailableAlpha)
        surface.hide()
    }

    @Test func unchangedAppsAreNotRedrawnAndChangedAppsAre() {
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        let apps = MenuSlots([.up: safari])
        surface.show(apps, at: center)
        surface.hide()
        surface.show(apps, at: center)
        #expect(surface.iconUpdateCount == 1)
        surface.show(MenuSlots([.up: mail]), at: center)
        #expect(surface.iconUpdateCount == 2)
        surface.hide()
    }

    @Test func centerWithoutAScreenIsTheAnchorAndOtherwiseOnTheScreen() {
        let result = AppKitAppMenuPanelSurface.center(for: center)
        if NSScreen.screens.isEmpty {
            #expect(result == center)
        } else {
            #expect(result.timestamp == center.timestamp)
        }
    }

    @Test func aHighlightedIconGrowsAndTheOthersStay() {
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        surface.show(MenuSlots([.up: safari, .right: mail]), at: center)
        surface.setHighlight(.up)
        #expect(surface.iconViews[MenuDirection.up.slotIndex].frame == AppMenuPanelLayout.iconFrame(for: .up, highlighted: true))
        #expect(surface.iconViews[MenuDirection.right.slotIndex].frame == AppMenuPanelLayout.iconFrame(for: .right))
        surface.setHighlight(.right)
        #expect(surface.iconViews[MenuDirection.up.slotIndex].frame == AppMenuPanelLayout.iconFrame(for: .up))
        #expect(surface.iconViews[MenuDirection.right.slotIndex].frame == AppMenuPanelLayout.iconFrame(for: .right, highlighted: true))
        surface.setHighlight(nil)
        #expect(surface.iconViews[MenuDirection.right.slotIndex].frame == AppMenuPanelLayout.iconFrame(for: .right))
        surface.hide()
    }

    @Test func hidingAndShowingAgainRestoresNormalSize() {
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        let apps = MenuSlots([.up: safari])
        surface.show(apps, at: center)
        surface.setHighlight(.up)
        surface.hide()
        surface.show(apps, at: center)
        #expect(surface.iconViews[MenuDirection.up.slotIndex].frame == AppMenuPanelLayout.iconFrame(for: .up))
        surface.hide()
    }

    @Test func highlightingWhileIdleIsSafe() {
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        surface.setHighlight(.up)
        surface.setHighlight(nil)
        #expect(surface.panel == nil)
    }

    @Test func anUnavailableIconIsRedrawnOnTheNextShowAndAFoundOneIsNot() {
        let missing = MissingApps(["gone"])
        let icons = LauncherIconCache(
            loadIcon: { missing.ids.contains($0) ? nil : NSImage(size: NSSize(width: 1, height: 1)) },
            fallbackIcon: { NSImage(size: NSSize(width: 2, height: 2)) }
        )
        let gone = LauncherApp(bundleIdentifier: "gone", name: "Gone")!
        let surface = AppKitAppMenuPanelSurface(icons: icons)
        let apps = MenuSlots([.up: gone])
        surface.show(apps, at: center)
        surface.hide()
        #expect(surface.iconViews[MenuDirection.up.slotIndex].alphaValue == AppKitAppMenuPanelSurface.unavailableAlpha)
        // The app gets installed: the next show picks it up although the slots did not change.
        missing.ids.removeAll()
        surface.show(apps, at: center)
        #expect(surface.iconViews[MenuDirection.up.slotIndex].alphaValue == 1)
        #expect(surface.iconUpdateCount == 2)
        surface.hide()
        // Everything found now: no further redraw.
        surface.show(apps, at: center)
        #expect(surface.iconUpdateCount == 2)
        surface.hide()
    }
}
