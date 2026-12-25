import AppKit
import GestoCore
import Testing

@MainActor
private final class FakeSurface: GestureDialogSurface {
    var isOnScreen = true
    var isTopmost = false
    private(set) var askedPoints: [NSPoint] = []

    func isTopmost(at screenPoint: NSPoint) -> Bool {
        askedPoints.append(screenPoint)
        return isTopmost
    }
}

@MainActor
@Suite("Gesture dialog presence")
struct GestureDialogPresenceTests {
    private final class App {
        var isActive = true
    }

    private let app = App()
    private let point = GesturePoint(x: 30, y: 100, timestamp: 0)

    private func makePresence() -> GestureDialogPresence {
        GestureDialogPresence(isAppActive: { [app] in app.isActive }, primaryScreenHeight: { 900 })
    }

    @Test func withoutASurfaceNothingIsInFront() {
        #expect(!makePresence().isFrontmost(at: point))
    }

    @Test func aVisibleSurfaceOfTheActiveAppIsInFrontWithoutAskingTheWindowServer() {
        let presence = makePresence()
        let surface = FakeSurface()
        presence.attach(surface)
        #expect(presence.isFrontmost(at: point))
        #expect(surface.askedPoints.isEmpty)
    }

    @Test func whileInactiveOnlyAPressOnTheSurfaceCountsInAppKitCoordinates() {
        app.isActive = false
        let presence = makePresence()
        let surface = FakeSurface()
        presence.attach(surface)
        #expect(!presence.isFrontmost(at: point))
        surface.isTopmost = true
        #expect(presence.isFrontmost(at: point))
        #expect(surface.askedPoints.last == NSPoint(x: 30, y: 800))
    }

    @Test func anInvisibleSurfaceIsNeverInFrontAndNeverAsked() {
        app.isActive = false
        let presence = makePresence()
        let surface = FakeSurface()
        surface.isOnScreen = false
        surface.isTopmost = true
        presence.attach(surface)
        #expect(!presence.isFrontmost(at: point))
        #expect(surface.askedPoints.isEmpty)
    }

    @Test func detachingAForeignSurfaceKeepsTheAttachedOne() {
        let presence = makePresence()
        let surface = FakeSurface()
        let other = FakeSurface()
        presence.attach(surface)
        presence.detach(other)
        #expect(presence.isFrontmost(at: point))
        presence.detach(surface)
        #expect(!presence.isFrontmost(at: point))
    }

    @Test func aReleasedSurfaceIsNotInFront() {
        let presence = makePresence()
        var surface: FakeSurface? = FakeSurface()
        presence.attach(surface!)
        surface = nil
        #expect(!presence.isFrontmost(at: point))
    }

    @Test func onAttachRunsOncePerRegistration() {
        let presence = makePresence()
        var count = 0
        presence.onAttach = { count += 1 }
        let surface = FakeSurface()
        presence.attach(surface)
        presence.attach(surface)
        #expect(count == 1)
        presence.detach(surface)
        presence.attach(surface)
        #expect(count == 2)
    }
}
