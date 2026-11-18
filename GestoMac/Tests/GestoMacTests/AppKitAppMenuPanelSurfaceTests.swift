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
        // On screen after `show`, gone after `hide`, above full-screen apps and on every Space.
        #expect(panel.isVisible)
        #expect(panel.level == .screenSaver)
        #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
        // The panel is centred on the ring centre, with the y flip against the primary screen.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        #expect(abs(panel.frame.midX - 600) <= 1)
        #expect(abs(panel.frame.midY - (primaryHeight - 400)) <= 1)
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
        #expect(result.timestamp == center.timestamp)
        guard let primary = NSScreen.screens.first else {
            #expect(result == center)
            return
        }
        // The whole ring lies inside the visible area of some screen (AppKit coordinates, y up).
        let size = AppMenuPanelLayout.panelSize
        let ring = CGRect(
            x: result.x - size.width / 2,
            y: primary.frame.height - result.y - size.height / 2,
            width: size.width,
            height: size.height
        )
        #expect(NSScreen.screens.contains { $0.visibleFrame.insetBy(dx: -1, dy: -1).contains(ring) })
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

    @Test func appliedMaterialIsNilBeforeTheFirstShow() {
        #expect(AppKitAppMenuPanelSurface(icons: cache()).appliedMaterial == nil)
    }

    @Test func defaultInitUsesTheVisualEffectBackground() throws {
        let surface = AppKitAppMenuPanelSurface(icons: cache())
        surface.show(MenuSlots([.up: safari]), at: center)
        #expect(surface.appliedMaterial == .visualEffect)
        #expect(surface.panel?.contentView is NSVisualEffectView)
        #expect(surface.iconViews[0].superview === surface.contentContainer)
        surface.hide()
    }

    @Test func liquidGlassMaterialUsesARoundGlassView() {
        let box = MenuMaterialBox(.liquidGlass)
        let surface = AppKitAppMenuPanelSurface(icons: cache(), material: { box.value })
        surface.show(MenuSlots([.up: safari]), at: center)
        if #available(macOS 26, *) {
            let glass = surface.panel?.contentView as? NSGlassEffectView
            #expect(glass != nil)
            #expect(glass?.cornerRadius == AppMenuPanelLayout.panelSize.width / 2)
            #expect(glass?.contentView === surface.contentContainer)
        } else {
            #expect(surface.panel?.contentView is NSVisualEffectView)
        }
        #expect(surface.appliedMaterial == .liquidGlass)
        surface.hide()
    }

    @Test func changingTheMaterialSwapsOnlyTheBackground() {
        let box = MenuMaterialBox(.visualEffect)
        let surface = AppKitAppMenuPanelSurface(icons: cache(), material: { box.value })
        let apps = MenuSlots([.up: safari])
        surface.show(apps, at: center)
        let panel = surface.panel
        let icons = surface.iconViews
        let background = panel?.contentView
        let updates = surface.iconUpdateCount

        box.value = .liquidGlass
        surface.show(apps, at: center)

        #expect(surface.panel === panel)
        #expect(surface.appliedMaterial == .liquidGlass)
        if #available(macOS 26, *) {
            let glass = surface.panel?.contentView as? NSGlassEffectView
            #expect(glass != nil)
            #expect(glass?.contentView === surface.contentContainer)
        } else {
            #expect(surface.panel?.contentView is NSVisualEffectView)
            #expect(surface.contentContainer?.superview === surface.panel?.contentView)
        }
        #expect(zip(surface.iconViews, icons).allSatisfy { $0 === $1 })
        #expect(surface.iconViews[0].superview === surface.contentContainer)
        for direction in MenuDirection.allCases {
            #expect(surface.iconViews[direction.slotIndex].frame == AppMenuPanelLayout.iconFrame(for: direction))
        }
        #expect(surface.iconUpdateCount == updates)
        #expect(surface.panel?.contentView !== background)
        surface.hide()
    }

    @Test func changingBackToVisualEffectReusesContent() {
        let box = MenuMaterialBox(.liquidGlass)
        let surface = AppKitAppMenuPanelSurface(icons: cache(), material: { box.value })
        let apps = MenuSlots([.up: safari])
        surface.show(apps, at: center)
        let panel = surface.panel
        let icons = surface.iconViews
        let background = panel?.contentView
        let updates = surface.iconUpdateCount

        surface.hide()
        box.value = .visualEffect
        surface.show(apps, at: center)

        #expect(surface.panel === panel)
        #expect(surface.appliedMaterial == .visualEffect)
        #expect(surface.panel?.contentView is NSVisualEffectView)
        #expect(surface.panel?.contentView !== background)
        #expect(surface.contentContainer?.superview === surface.panel?.contentView)
        #expect(zip(surface.iconViews, icons).allSatisfy { $0 === $1 })
        #expect(surface.iconViews[0].superview === surface.contentContainer)
        #expect(surface.iconUpdateCount == updates)
        surface.hide()
    }

    @Test(arguments: [OverlayMaterial.visualEffect, .liquidGlass])
    func unchangedMaterialKeepsTheBackground(material: OverlayMaterial) {
        let box = MenuMaterialBox(material)
        let surface = AppKitAppMenuPanelSurface(icons: cache(), material: { box.value })
        surface.show(MenuSlots([.up: safari]), at: center)
        let background = surface.panel?.contentView
        surface.hide()
        surface.show(MenuSlots([.up: safari]), at: center)
        #expect(surface.panel?.contentView === background)
        surface.hide()
    }
}

@MainActor
private final class MenuMaterialBox {
    var value: OverlayMaterial
    init(_ value: OverlayMaterial) { self.value = value }
}
