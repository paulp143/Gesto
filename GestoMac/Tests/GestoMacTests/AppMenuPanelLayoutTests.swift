import CoreGraphics
import GestoCore
import Testing

@Suite("AppMenuPanelLayout")
struct AppMenuPanelLayoutTests {
    @Test func panelIsTheRingSquare() {
        #expect(AppMenuPanelLayout.panelSize == CGSize(width: 224, height: 224))
    }

    @Test(arguments: MenuDirection.allCases)
    func everyIconLiesInsideThePanel(direction: MenuDirection) {
        let panel = CGRect(origin: .zero, size: AppMenuPanelLayout.panelSize)
        #expect(panel.contains(AppMenuPanelLayout.iconFrame(for: direction)))
    }

    @Test(arguments: MenuDirection.allCases)
    func theIconCentreMatchesTheRingOffsetWithTheVerticalFlip(direction: MenuDirection) {
        let frame = AppMenuPanelLayout.iconFrame(for: direction)
        let offset = AppMenuPanelLayout.ring.iconCenterOffset(for: direction)
        #expect(abs(frame.midX - (112 + offset.dx)) < 1e-9)
        // AppKit y is up: an icon "up" on screen has a larger y than the panel centre.
        #expect(abs(frame.midY - (112 - offset.dy)) < 1e-9)
        #expect(Double(frame.width) == AppMenuPanelLayout.ring.iconSize)
    }

    @Test func upIsAboveDownInViewCoordinates() {
        #expect(AppMenuPanelLayout.iconFrame(for: .up).midY > AppMenuPanelLayout.iconFrame(for: .down).midY)
        #expect(AppMenuPanelLayout.iconFrame(for: .right).midX > AppMenuPanelLayout.iconFrame(for: .left).midX)
    }

    @Test(arguments: MenuDirection.allCases)
    func aHighlightedIconGrowsAroundTheSameCentre(direction: MenuDirection) {
        let normal = AppMenuPanelLayout.iconFrame(for: direction)
        let big = AppMenuPanelLayout.iconFrame(for: direction, highlighted: true)
        #expect(abs(big.midX - normal.midX) < 1e-9)
        #expect(abs(big.midY - normal.midY) < 1e-9)
        #expect(abs(Double(big.width) - Double(normal.width) * AppMenuRing.highlightScale) < 1e-9)
    }

    @Test(arguments: MenuDirection.allCases)
    func aHighlightedIconStaysInsideThePanel(direction: MenuDirection) {
        let panel = CGRect(origin: .zero, size: AppMenuPanelLayout.panelSize)
        #expect(panel.contains(AppMenuPanelLayout.iconFrame(for: direction, highlighted: true)))
    }
}
