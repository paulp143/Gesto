import GestoCore
import Testing

@MainActor
@Suite("AppMenuPanelController")
struct AppMenuPanelControllerTests {
    private let apps = MenuSlots([.up: LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!])
    private let other = MenuSlots([.down: LauncherApp(bundleIdentifier: "com.apple.mail", name: "Mail")!])
    private let center = GesturePoint(x: 300, y: 200, timestamp: 1)

    @Test func showIsPassedToTheSurface() {
        let surface = RecordingAppMenuPanelSurface()
        let controller = AppMenuPanelController(surface: surface)
        controller.present(.show(apps, center: center))
        #expect(surface.calls == [.show(apps, center)])
        #expect(controller.isVisible)
    }

    @Test func hideReachesTheSurfaceOnlyWhileVisible() {
        let surface = RecordingAppMenuPanelSurface()
        let controller = AppMenuPanelController(surface: surface)
        controller.present(.hide)
        #expect(surface.calls.isEmpty)
        controller.present(.show(apps, center: center))
        controller.present(.hide)
        controller.present(.hide)
        #expect(surface.calls == [.show(apps, center), .hide])
        #expect(!controller.isVisible)
    }

    @Test func noneMakesNoCall() {
        let surface = RecordingAppMenuPanelSurface()
        let controller = AppMenuPanelController(surface: surface)
        controller.present(.none)
        controller.present(.show(apps, center: center))
        controller.present(.none)
        #expect(surface.calls == [.show(apps, center)])
    }

    @Test func aSecondShowReplacesTheFirst() {
        let surface = RecordingAppMenuPanelSurface()
        let controller = AppMenuPanelController(surface: surface)
        controller.present(.show(apps, center: center))
        controller.present(.show(other, center: center))
        #expect(surface.calls == [.show(apps, center), .show(other, center)])
        #expect(controller.isVisible)
    }
}
