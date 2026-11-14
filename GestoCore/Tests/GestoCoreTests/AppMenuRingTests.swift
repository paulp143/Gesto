import Testing
@testable import GestoCore

@Suite("AppMenuRing")
struct AppMenuRingTests {
    private let ring = AppMenuRing.standard
    private let center = GesturePoint(x: 500, y: 400, timestamp: 0)

    private func point(_ dx: Double, _ dy: Double) -> GesturePoint {
        GesturePoint(x: center.x + dx, y: center.y + dy, timestamp: 0)
    }

    @Test(arguments: MenuDirection.allCases)
    func theIconCentreHitsItsOwnDirection(direction: MenuDirection) {
        let offset = ring.iconCenterOffset(for: direction)
        #expect(ring.direction(at: point(offset.dx, offset.dy), center: center) == direction)
    }

    @Test(arguments: MenuDirection.allCases)
    func everyCornerOfAnIconHitsTheSameDirection(direction: MenuDirection) {
        let offset = ring.iconCenterOffset(for: direction)
        let half = ring.iconSize / 2
        for (sx, sy) in [(-1.0, -1.0), (1, -1), (-1, 1), (1, 1)] {
            let hit = ring.direction(at: point(offset.dx + sx * half, offset.dy + sy * half), center: center)
            #expect(hit == direction, "\(direction) corner \(sx),\(sy)")
        }
    }

    @Test func iconsStayInsideTheRingAndDoNotOverlap() {
        var frames: [(minX: Double, minY: Double, maxX: Double, maxY: Double)] = []
        for direction in MenuDirection.allCases {
            let offset = ring.iconCenterOffset(for: direction)
            let half = ring.iconSize / 2
            let frame = (minX: offset.dx - half, minY: offset.dy - half, maxX: offset.dx + half, maxY: offset.dy + half)
            #expect(abs(frame.minX) <= ring.outerRadius && abs(frame.maxX) <= ring.outerRadius)
            #expect(abs(frame.minY) <= ring.outerRadius && abs(frame.maxY) <= ring.outerRadius)
            frames.append(frame)
        }
        for i in frames.indices {
            for j in frames.indices where j > i {
                let a = frames[i], b = frames[j]
                let overlaps = a.minX < b.maxX && b.minX < a.maxX && a.minY < b.maxY && b.minY < a.maxY
                #expect(!overlaps, "\(i) and \(j)")
            }
        }
    }

    @Test func insideTheDeadZoneHitsNothing() {
        #expect(ring.direction(at: point(0, 0), center: center) == nil)
        #expect(ring.direction(at: point(0, -(ring.innerRadius - 1)), center: center) == nil)
        #expect(ring.direction(at: point(0, -ring.innerRadius), center: center) == .up)
    }

    @Test func beyondTheOuterRadiusHitsNothing() {
        #expect(ring.direction(at: point(0, -ring.outerRadius), center: center) == .up)
        #expect(ring.direction(at: point(0, -(ring.outerRadius + 1)), center: center) == nil)
        #expect(ring.direction(at: point(300, 300), center: center) == nil)
    }

    @Test func nonFiniteInputHitsNothing() {
        #expect(ring.direction(at: GesturePoint(x: .nan, y: 0, timestamp: 0), center: center) == nil)
        #expect(ring.direction(at: point(40, 0), center: GesturePoint(x: .infinity, y: 0, timestamp: 0)) == nil)
    }

    /// The sector boundary is tan(22.5°). A point on it exactly is a floating-point tie whose
    /// result may differ in the last bit between platforms, so the test uses points a hair on
    /// either side. (The tie rule of the classifier itself is tested in `MenuDirectionClassificationTests`.)
    @Test func pointsJustOnEitherSideOfTheBoundaryGoToTheirSector() {
        let slope = 2.0.squareRoot() - 1
        #expect(ring.direction(at: point(60, -60 * slope * 0.999), center: center) == .right)
        #expect(ring.direction(at: point(60, -60 * slope * 1.001), center: center) == .upRight)
    }

    @Test func diameterIsTwiceTheOuterRadius() {
        #expect(ring.diameter == 224)
    }
}
