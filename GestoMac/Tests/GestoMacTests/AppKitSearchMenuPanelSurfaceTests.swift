import AppKit
import GestoCore
import Testing

/// Mutable material for the surface, so a test can change it between two shows.
@MainActor
private final class MaterialBox {
    var material: OverlayMaterial
    init(_ material: OverlayMaterial) { self.material = material }
}

@MainActor
@Suite("AppKit search menu panel surface")
struct AppKitSearchMenuPanelSurfaceTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private let origin = GesturePoint(x: 100, y: 100, timestamp: 0)
    private let titles = ["Google", "DuckDuckGo", "Finder"]

    @Test func createsNothingBeforeTheFirstShow() {
        let surface = AppKitSearchMenuPanelSurface()
        #expect(surface.panel == nil)
        surface.hide()
        #expect(surface.panel == nil)
    }

    @Test func createsOneLabelPerMaximumRow() {
        let surface = AppKitSearchMenuPanelSurface()
        surface.show(titles: titles, at: origin)
        #expect(surface.labels.count == SearchMenuEntry.maximumCount)
        #expect(surface.labels.prefix(3).map(\.stringValue) == titles)
        #expect(surface.labels.dropFirst(3).allSatisfy { $0.isHidden })
    }

    @Test func unchangedTitlesDoNotReassignLabels() {
        let surface = AppKitSearchMenuPanelSurface()
        surface.show(titles: titles, at: origin)
        surface.hide()
        surface.show(titles: titles, at: origin)
        #expect(surface.labelUpdateCount == 1)
    }

    @Test func changedTitlesReassignLabels() {
        let surface = AppKitSearchMenuPanelSurface()
        surface.show(titles: titles, at: origin)
        surface.show(titles: ["Wikipedia"], at: origin)
        #expect(surface.labelUpdateCount == 2)
        #expect(surface.labels.first?.stringValue == "Wikipedia")
        #expect(surface.labels.dropFirst().allSatisfy { $0.isHidden })
    }

    @Test func highlightFrameMatchesTheRow() {
        let surface = AppKitSearchMenuPanelSurface()
        surface.show(titles: titles, at: origin)
        #expect(surface.highlightView?.isHidden == true)
        surface.setHighlight(1)
        #expect(surface.highlightView?.frame == SearchMenuPanelLayout.rowFrame(1, rowCount: 3))
        #expect(surface.highlightView?.isHidden == false)
        surface.setHighlight(nil)
        #expect(surface.highlightView?.isHidden == true)
    }

    @Test func highlightIsHiddenAgainAfterAShow() {
        let surface = AppKitSearchMenuPanelSurface()
        surface.show(titles: titles, at: origin)
        surface.setHighlight(0)
        surface.show(titles: titles, at: origin)
        #expect(surface.highlightView?.isHidden == true)
    }

    @Test func panelFrameIsFlippedToAppKit() {
        // Primary screen 800 points high; top-left (100, 100) and a 3-row block of 96 points height.
        let frame = AppKitSearchMenuPanelSurface.frame(for: origin, rowCount: 3, primaryHeight: 800)
        #expect(frame == CGRect(x: 100, y: 604, width: 220, height: 96))
    }

    @Test func materialIsAppliedAndSwitchedOnlyWhenItChanges() {
        let box = MaterialBox(.visualEffect)
        let surface = AppKitSearchMenuPanelSurface(material: { box.material })
        surface.show(titles: titles, at: origin)
        #expect(surface.appliedMaterial == .visualEffect)
        box.material = .visualEffect
        surface.show(titles: titles, at: origin)
        #expect(surface.appliedMaterial == .visualEffect)
        box.material = .liquidGlass
        surface.show(titles: titles, at: origin)
        #expect(surface.appliedMaterial == .liquidGlass)
    }
}
