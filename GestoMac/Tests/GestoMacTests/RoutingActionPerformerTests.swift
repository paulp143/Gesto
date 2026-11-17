import GestoCore
import Testing

@MainActor
private final class RecordingShortcutPerformer: GestureActionPerformer {
    private(set) var performed: [BoundAction] = []

    func perform(_ action: BoundAction) {
        performed.append(action)
    }
}

@MainActor
private final class RecordingSystemPerformer: SystemFunctionPerformer {
    private(set) var performed: [SystemFunction] = []

    func perform(_ function: SystemFunction) {
        performed.append(function)
    }
}

@MainActor
@Suite("RoutingActionPerformer")
struct RoutingActionPerformerTests {
    @MainActor
    private final class Sinks {
        let shortcuts = RecordingShortcutPerformer()
        let system = RecordingSystemPerformer()
        var activatedApps: [LauncherApp] = []
        var openGestoSettingsCount = 0
        lazy var router = RoutingActionPerformer(
            shortcuts: shortcuts,
            systemFunctions: system,
            activateApp: { self.activatedApps.append($0) },
            openGestoSettings: { self.openGestoSettingsCount += 1 }
        )

        func settle() async {
            for _ in 0..<20 { await Task.yield() }
        }
    }

    private func makeRouter() -> (RoutingActionPerformer, RecordingShortcutPerformer, RecordingSystemPerformer) {
        let sinks = Sinks()
        return (sinks.router, sinks.shortcuts, sinks.system)
    }

    @Test(arguments: SystemFunction.allCases)
    func aSystemFunctionGoesOnlyToTheSystemPerformer(function: SystemFunction) {
        let (router, shortcuts, system) = makeRouter()
        router.perform(.system(function))
        #expect(system.performed == [function])
        #expect(shortcuts.performed.isEmpty)
    }

    @Test func aBuiltInActionGoesOnlyToTheShortcutPerformer() {
        let (router, shortcuts, system) = makeRouter()
        router.perform(.builtIn(.undo))
        #expect(shortcuts.performed == [.builtIn(.undo)])
        #expect(system.performed.isEmpty)
    }

    @Test func aProfileShortcutGoesOnlyToTheShortcutPerformer() throws {
        let (router, shortcuts, system) = makeRouter()
        let reload = CustomAction(title: "Reload Window", keys: try #require(KeyCombination(key: "r", modifiers: [.command])))
        router.perform(.custom(reload))
        #expect(shortcuts.performed == [.custom(reload)])
        #expect(system.performed.isEmpty)
    }

    @Test func theMenuActionStaysWithTheShortcutPerformer() {
        // `openAppMenu` is never performed by the dispatcher; if it ever arrives it is no system function.
        let (router, shortcuts, system) = makeRouter()
        router.perform(.builtIn(.openAppMenu))
        #expect(shortcuts.performed == [.builtIn(.openAppMenu)])
        #expect(system.performed.isEmpty)
    }

    @Test func activateAppRoutesOnlyToActivateAppClosure() async {
        let sinks = Sinks()
        sinks.router.perform(.activateApp(.finder))
        #expect(sinks.activatedApps.isEmpty)
        await sinks.settle()
        #expect(sinks.activatedApps == [.finder])
        #expect(sinks.openGestoSettingsCount == 0)
        #expect(sinks.shortcuts.performed.isEmpty)
        #expect(sinks.system.performed.isEmpty)
    }

    @Test func openGestoSettingsRoutesOnlyToOpenGestoSettingsClosure() async {
        let sinks = Sinks()
        sinks.router.perform(.builtIn(.openGestoSettings))
        #expect(sinks.openGestoSettingsCount == 0)
        await sinks.settle()
        #expect(sinks.openGestoSettingsCount == 1)
        #expect(sinks.activatedApps.isEmpty)
        #expect(sinks.shortcuts.performed.isEmpty)
        #expect(sinks.system.performed.isEmpty)
    }
}
