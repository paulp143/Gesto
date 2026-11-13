import AppKit
import GestoCore
import Testing

@MainActor
@Suite("AppKit menu panel surface")
struct AppKitMenuPanelSurfaceTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private let anchor = GesturePoint(x: 600, y: 400, timestamp: 0)

    private var content: MenuPanelContent {
        MenuPresentation.content(for: .root(MenuSlots([
            .up: .entry(MenuEntry(action: .bound(.builtIn(.undo)), title: "Undo")),
        ])))
    }

    @Test func createsNothingBeforeTheFirstShow() {
        #expect(AppKitMenuPanelSurface().panel == nil)
    }

    @Test func hidingAndHighlightingWhileIdleIsSafe() {
        let surface = AppKitMenuPanelSurface()
        surface.hide()
        surface.setHighlight(.up)
        surface.setHighlight(nil)
        #expect(surface.panel == nil)
    }

    @Test func showCreatesAClickThroughPanelOfTheLayoutSize() throws {
        let surface = AppKitMenuPanelSurface()
        surface.show(content, at: anchor)
        let panel = try #require(surface.panel)
        #expect(panel.ignoresMouseEvents)
        #expect(panel.animationBehavior == .none)
        #expect(!panel.canBecomeKey)
        #expect(panel.frame.size == MenuPanelLayout.panelSize)
        surface.hide()
        #expect(!panel.isVisible)
    }

    @Test func theSamePanelIsReusedAcrossShows() throws {
        let surface = AppKitMenuPanelSurface()
        surface.show(content, at: anchor)
        let first = try #require(surface.panel)
        surface.hide()
        surface.show(content, at: anchor)
        #expect(surface.panel === first)
        surface.hide()
    }

    @Test func labelsShowTheCellTexts() throws {
        let surface = AppKitMenuPanelSurface()
        surface.show(content, at: anchor)
        let panel = try #require(surface.panel)
        let texts = allLabelTexts(in: panel.contentView)
        #expect(texts.contains("↑ Undo"))
        #expect(texts.contains(MenuPresentation.rootTitle))
        surface.hide()
    }

    private func allLabelTexts(in view: NSView?) -> [String] {
        guard let view else { return [] }
        var texts: [String] = []
        if let field = view as? NSTextField { texts.append(field.stringValue) }
        for subview in view.subviews { texts += allLabelTexts(in: subview) }
        return texts
    }
}
