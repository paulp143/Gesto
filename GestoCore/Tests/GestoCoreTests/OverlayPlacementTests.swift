import Testing
@testable import GestoCore

@Suite("Overlay placement (issue #177)")
struct OverlayPlacementTests {
    private let frame = OverlayRect(x: 0, y: 0, width: 1440, height: 900)

    private func origin(
        _ position: OverlayPosition,
        width: Double = 200,
        height: Double = 60,
        pointer: OverlayPoint? = nil,
        in frame: OverlayRect? = nil,
        margin: Double = OverlayPlacement.margin,
        pointerOffset: Double = OverlayPlacement.pointerOffset
    ) -> OverlayPoint {
        OverlayPlacement.origin(
            for: position,
            width: width,
            height: height,
            pointer: pointer,
            in: frame ?? self.frame,
            margin: margin,
            pointerOffset: pointerOffset
        )
    }

    // MARK: origin

    @Test func bottomCenterMatchesTheLegacyHudFrame() {
        // The macOS HUD was centered with a 24 pt bottom margin; this must stay the same.
        #expect(origin(.bottomCenter) == OverlayPoint(x: 620, y: 816))
    }

    @Test func presetsLandOnTheirCorners() {
        #expect(origin(OverlayPreset.topLeft.position) == OverlayPoint(x: 24, y: 24))
        #expect(origin(OverlayPreset.bottomRight.position) == OverlayPoint(x: 1216, y: 816))
        #expect(origin(OverlayPreset.center.position) == OverlayPoint(x: 620, y: 420))
        #expect(origin(OverlayPreset.topCenter.position) == OverlayPoint(x: 620, y: 24))
    }

    @Test func overlayWiderThanTheFrameStaysOnTheScreen() {
        #expect(origin(.bottomCenter, width: 1500).x == 0)
    }

    @Test func pointerAddsTheOffset() {
        #expect(origin(.pointer, pointer: OverlayPoint(x: 100, y: 100)) == OverlayPoint(x: 124, y: 124))
    }

    @Test func scaledPointerOffsetAndMarginForDevicePixels() {
        let result = origin(.pointer, pointer: OverlayPoint(x: 100, y: 100), margin: 48, pointerOffset: 48)
        #expect(result == OverlayPoint(x: 148, y: 148))
    }

    @Test func pointerIsClampedIntoTheFrame() {
        let result = origin(.pointer, pointer: OverlayPoint(x: 1430, y: 890))
        #expect(result == OverlayPoint(x: 1240, y: 840))
    }

    @Test func pointerWithoutPointerFallsBackToBottomCenter() {
        #expect(origin(.pointer, pointer: nil) == OverlayPoint(x: 620, y: 816))
        #expect(origin(.pointer, pointer: OverlayPoint(x: .nan, y: 5)) == OverlayPoint(x: 620, y: 816))
    }

    @Test func secondMonitorOffsetsTheResult() {
        let monitor = OverlayRect(x: -1920, y: 0, width: 1920, height: 1080)
        #expect(origin(.bottomCenter, in: monitor) == OverlayPoint(x: -1060, y: 996))
    }

    @Test func resultIsRoundedDown() {
        // 24 + 0.333 * (1440 - 48 - 200) = 420.936
        #expect(origin(.screen(RelativePoint(x: 333, y: 0))).x == 420)
    }

    @Test func nonFiniteInputsGiveAFinitePoint() {
        let result = origin(.bottomCenter, width: .nan)
        #expect(result == OverlayPoint(x: 0, y: 0))
        let infiniteFrame = OverlayRect(x: .infinity, y: .nan, width: 10, height: 10)
        #expect(origin(.bottomCenter, in: infiniteFrame) == OverlayPoint(x: 0, y: 0))
    }

    // MARK: relativePoint

    @Test func relativePointInvertsEveryScreenPreset() {
        for preset in OverlayPreset.allCases where preset != .pointer {
            guard case .screen(let expected) = preset.position else {
                Issue.record("preset \(preset) is not a screen position")
                continue
            }
            let placed = origin(preset.position)
            let point = OverlayPlacement.relativePoint(forOrigin: placed, width: 200, height: 60, in: frame)
            #expect(point == expected, "\(preset)")
        }
    }

    @Test func relativePointIsClamped() {
        let low = OverlayPlacement.relativePoint(forOrigin: OverlayPoint(x: -500, y: -500), width: 200, height: 60, in: frame)
        let high = OverlayPlacement.relativePoint(forOrigin: OverlayPoint(x: 5000, y: 5000), width: 200, height: 60, in: frame)
        #expect(low == RelativePoint(x: 0, y: 0))
        #expect(high == RelativePoint(x: 1000, y: 1000))
    }

    @Test func axisWithoutFreeSpaceGives500() {
        // 1440 - 48 - 1400 < 0 on x; y still has room.
        let point = OverlayPlacement.relativePoint(forOrigin: OverlayPoint(x: 0, y: 816), width: 1400, height: 60, in: frame)
        #expect(point == RelativePoint(x: 500, y: 1000))
    }

    @Test func nonFiniteRelativePointGives500() {
        let point = OverlayPlacement.relativePoint(forOrigin: OverlayPoint(x: .nan, y: .infinity), width: 200, height: 60, in: frame)
        #expect(point == RelativePoint(x: 500, y: 500))
    }

    // MARK: preview geometry

    @Test func previewMarginIsScaledFromA1440WideScreen() {
        #expect(abs(OverlayPreviewGeometry.margin - 4.8) < 1e-9)
    }

    @Test func previewFractionsMatchThePlan() {
        let hud = OverlayPreviewGeometry.fraction(.hud)
        let bar = OverlayPreviewGeometry.fraction(.helpBar)
        #expect(hud.width == 0.12 && hud.height == 0.07)
        #expect(bar.width == 0.45 && bar.height == 0.12)
    }

    @Test func previewPlaceholderTopLeft() {
        let box = OverlayPreviewGeometry.placeholder(for: OverlayPreset.topLeft.position, kind: .hud)
        #expect(box.x == 4 && box.y == 4)
        #expect(abs(box.width - 34.56) < 1e-9)
        #expect(abs(box.height - 12.6) < 1e-9)
    }

    @Test func previewPlaceholderForThePointerIsCentered() {
        let box = OverlayPreviewGeometry.placeholder(for: .pointer, kind: .hud)
        #expect(box.x == 126)
        #expect(box.y == 83)
    }

    @Test func previewCommittedPointIsClamped() {
        #expect(OverlayPreviewGeometry.committedPoint(x: -50, y: -50, kind: .hud) == RelativePoint(x: 0, y: 0))
        #expect(OverlayPreviewGeometry.committedPoint(x: 1000, y: 1000, kind: .hud) == RelativePoint(x: 1000, y: 1000))
    }

    @Test func previewCommittedPointInvertsThePlaceholderWithinOnePixel() {
        // The placeholder origin is rounded down to a whole pixel of the 288 pt preview, so the inverse
        // is off by less than one pixel on each axis: at most 7 per mille (the help bar has the least free room).
        for kind in [OverlayPreviewGeometry.Kind.hud, .helpBar] {
            let position = OverlayPreset.bottomCenter.position
            let box = OverlayPreviewGeometry.placeholder(for: position, kind: kind)
            let point = OverlayPreviewGeometry.committedPoint(x: box.x, y: box.y, kind: kind)
            #expect(abs(point.x - 500) <= 7, "\(kind) x \(point.x)")
            #expect(abs(point.y - 1000) <= 7, "\(kind) y \(point.y)")
        }
    }
}
