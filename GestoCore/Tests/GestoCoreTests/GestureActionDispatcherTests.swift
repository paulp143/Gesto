import Testing
@testable import GestoCore

/// Records performed actions instead of sending shortcuts.
@MainActor
private final class RecordingPerformer: GestureActionPerformer {
    private(set) var performed: [BoundAction] = []

    func perform(_ action: BoundAction) {
        performed.append(action)
    }
}

@Suite("GestureActionDispatcher")
@MainActor
struct GestureActionDispatcherTests {
    @Test func performsEnabledAction() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .enabled(.builtIn(.undo)))
        #expect(performer.performed == [.builtIn(.undo)])
    }

    @Test func functionMenuIsNotPerformedByDispatcher() {
        let performer = RecordingPerformer()
        let map = ActionMap([Gesture(.down, .right, .down): .appFunctionMenu])
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: map), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.down, .right, .down)) == .enabled(.builtIn(.appFunctionMenu)))
        #expect(performer.performed.isEmpty)
    }

    @Test func dispatchPerformsActivateApp() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.left, .right, .up)) == .enabled(.activateApp(.finder)))
        #expect(performer.performed == [.activateApp(.finder)])
    }

    @Test func disabledActionPerformsNothing() {
        let performer = RecordingPerformer()
        let resolver = ActionResolver(map: .globalDefaults, disabledActions: [.searchMenu])
        let dispatcher = GestureActionDispatcher(resolver: resolver, performer: performer)
        #expect(dispatcher.dispatch(Gesture(.down, .right)) == .disabled(.searchMenu))
        #expect(performer.performed.isEmpty)
    }

    @Test func unknownGesturePerformsNothing() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.up)) == .unbound)
        #expect(performer.performed.isEmpty)
    }

    @Test func resolverUpdateAppliesToNextGesture() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        dispatcher.dispatch(Gesture(.up, .left))
        dispatcher.resolver.disabledActions = [.undo]
        dispatcher.dispatch(Gesture(.up, .left))
        dispatcher.resolver.disabledActions = []
        dispatcher.dispatch(Gesture(.up, .left))
        #expect(performer.performed == [.builtIn(.undo), .builtIn(.undo)])
    }

    @Test("a disabled action never reaches the performer", arguments: GestureAction.allCases)
    func disabledActionNeverReachesPerformer(_ action: GestureAction) {
        let performer = RecordingPerformer()
        let map = ActionMap.globalDefaults
        let dispatcher = GestureActionDispatcher(
            resolver: ActionResolver(map: map, disabledActions: [action]),
            performer: performer
        )
        for (gesture, bound) in map.bindings where bound == action {
            #expect(dispatcher.dispatch(gesture) == .disabled(action))
        }
        #expect(performer.performed.isEmpty)
    }

    @Test func swappingTheWholeResolverAppliesToNextGesture() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        dispatcher.resolver = ActionResolver(map: ActionMap([Gesture(.up): .redo]))
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .unbound)
        #expect(dispatcher.dispatch(Gesture(.up)) == .enabled(.builtIn(.redo)))
        #expect(performer.performed == [.builtIn(.redo)])
    }

    @Test func applyCopiesSwitchesAndKeepsBindings() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        dispatcher.apply(GestoSettings(disabledActions: [.undo]))
        #expect(dispatcher.resolver.bindings == ActionBindings(.globalDefaults))
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .disabled(.undo))
        dispatcher.apply(GestoSettings())
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .enabled(.builtIn(.undo)))
        #expect(performer.performed == [.builtIn(.undo)])
    }

    @Test func applyIgnoresThePauseFlag() {
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: RecordingPerformer())
        dispatcher.apply(GestoSettings(gesturesEnabled: false, disabledActions: [.redo]))
        #expect(dispatcher.resolver.disabledActions == [.redo])
    }

    @Test func openAppMenuIsResolvedButNeverPerformed() {
        let performer = RecordingPerformer()
        let dispatcher = GestureActionDispatcher(resolver: ActionResolver(map: .globalDefaults), performer: performer)
        #expect(dispatcher.dispatch(Gesture(.down)) == .enabled(.builtIn(.openAppMenu)))
        #expect(performer.performed.isEmpty)
    }

    @Test func aSystemFunctionReachesThePerformerEvenWithEveryActionSwitchedOff() {
        let performer = RecordingPerformer()
        let bindings = ActionBindings([Gesture(.up): .system(.volumeUp)])
        let resolver = ActionResolver(bindings: bindings, disabledActions: Set(GestureAction.allCases))
        let dispatcher = GestureActionDispatcher(resolver: resolver, performer: performer)
        #expect(dispatcher.dispatch(Gesture(.up)) == .enabled(.system(.volumeUp)))
        #expect(performer.performed == [.system(.volumeUp)])
    }

    @Test func aSystemFunctionDescriptionNamesTheFunction() {
        #expect(BoundAction.system(.volumeUp).description == "system(volumeUp)")
        #expect(ActionResolution.enabled(.system(.missionControl)).description == "system(missionControl)")
    }

    // MARK: Quit confirmation (issue #77)

    private let quit = Gesture(.up, .down, .up, .left)
    private let confirmation = Gesture(.up, .down, .up, .right)

    private func quitDispatcher(
        bindings: ActionBindings = ActionBindings(.globalDefaults),
        performer: RecordingPerformer
    ) -> GestureActionDispatcher {
        GestureActionDispatcher(resolver: ActionResolver(bindings: bindings), performer: performer)
    }

    @Test func quitGestureWaitsForConfirmation() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        #expect(dispatcher.dispatch(quit) == .awaitingConfirmation(confirmation))
        #expect(dispatcher.pendingConfirmation == confirmation)
        #expect(performer.performed.isEmpty)
    }

    @Test func confirmationGesturePerformsQuit() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        dispatcher.dispatch(quit)
        #expect(dispatcher.dispatch(confirmation) == .enabled(.builtIn(.quitApp)))
        #expect(performer.performed == [.builtIn(.quitApp)])
        #expect(dispatcher.pendingConfirmation == nil)
    }

    @Test func otherGestureCancelsWithoutPerforming() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        dispatcher.dispatch(quit)
        #expect(dispatcher.dispatch(Gesture(.up, .left)) == .confirmationCancelled)
        #expect(dispatcher.pendingConfirmation == nil)
        #expect(performer.performed.isEmpty)
    }

    @Test func cancellingStrokeBoundElsewhereRunsNothing() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        dispatcher.dispatch(quit)
        #expect(dispatcher.dispatch(Gesture(.left)) == .confirmationCancelled)
        #expect(performer.performed.isEmpty)
    }

    @Test func menuGestureDoesNotOpenMenuWhilePending() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        dispatcher.dispatch(quit)
        #expect(dispatcher.preview(Gesture(.down)).opensMenu == false)
        #expect(dispatcher.dispatch(Gesture(.down)) == .confirmationCancelled)
        #expect(performer.performed.isEmpty)
    }

    @Test func cancelPendingConfirmationClearsState() {
        let dispatcher = quitDispatcher(performer: RecordingPerformer())
        dispatcher.dispatch(quit)
        dispatcher.cancelPendingConfirmation()
        #expect(dispatcher.pendingConfirmation == nil)
        dispatcher.cancelPendingConfirmation()
        #expect(dispatcher.pendingConfirmation == nil)
    }

    @Test func changeCallbackFiresOnlyOnChange() {
        let dispatcher = quitDispatcher(performer: RecordingPerformer())
        let changes = ChangeRecorder()
        dispatcher.onPendingConfirmationChange = { changes.record($0) }
        dispatcher.dispatch(quit)
        dispatcher.cancelPendingConfirmation()
        dispatcher.cancelPendingConfirmation()
        #expect(changes.values == [confirmation, nil])
    }

    @Test func confirmationOffSendsQuitImmediately() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        dispatcher.apply(GestoSettings(quitConfirmation: QuitConfirmation(isEnabled: false)))
        #expect(dispatcher.dispatch(quit) == .enabled(.builtIn(.quitApp)))
        #expect(performer.performed == [.builtIn(.quitApp)])
    }

    @Test func confirmationWinsOverProfileBinding() {
        let performer = RecordingPerformer()
        let bindings = ActionBindings(.globalDefaults).overlaid(with: ActionBindings([confirmation: .builtIn(.redo)]))
        let dispatcher = quitDispatcher(bindings: bindings, performer: performer)
        dispatcher.dispatch(quit)
        #expect(dispatcher.dispatch(confirmation) == .enabled(.builtIn(.quitApp)))
        #expect(performer.performed == [.builtIn(.quitApp)])
    }

    @Test func profileQuitBindingAsksForConfirmation() {
        let bindings = ActionBindings([Gesture(.right, .left): .builtIn(.quitApp)])
        let dispatcher = quitDispatcher(bindings: bindings, performer: RecordingPerformer())
        #expect(dispatcher.dispatch(Gesture(.right, .left)) == .awaitingConfirmation(confirmation))
    }

    @Test func profileOverrideOfQuitGestureDoesNotAsk() {
        let performer = RecordingPerformer()
        let bindings = ActionBindings(.globalDefaults).overlaid(with: ActionBindings([quit: .builtIn(.undo)]))
        let dispatcher = quitDispatcher(bindings: bindings, performer: performer)
        #expect(dispatcher.dispatch(quit) == .enabled(.builtIn(.undo)))
        #expect(dispatcher.pendingConfirmation == nil)
    }

    @Test func disabledQuitNeverAsks() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        dispatcher.resolver.disabledActions = [.quitApp]
        #expect(dispatcher.dispatch(quit) == .disabled(.quitApp))
        #expect(dispatcher.pendingConfirmation == nil)
        #expect(performer.performed.isEmpty)
    }

    @Test func disablingQuitWhilePendingBlocksConfirm() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        dispatcher.dispatch(quit)
        dispatcher.resolver.disabledActions = [.quitApp]
        #expect(dispatcher.dispatch(confirmation) == .disabled(.quitApp))
        #expect(performer.performed.isEmpty)
    }

    @Test func applyWithChangedConfirmationCancelsPending() {
        let dispatcher = quitDispatcher(performer: RecordingPerformer())
        dispatcher.dispatch(quit)
        dispatcher.apply(GestoSettings(quitConfirmation: QuitConfirmation(gesture: Gesture(.up, .left))))
        #expect(dispatcher.pendingConfirmation == nil)
    }

    @Test func applyWithSameConfirmationKeepsPending() {
        let dispatcher = quitDispatcher(performer: RecordingPerformer())
        dispatcher.dispatch(quit)
        dispatcher.apply(GestoSettings())
        #expect(dispatcher.pendingConfirmation == confirmation)
    }

    @Test func previewHasNoSideEffects() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        #expect(dispatcher.preview(quit) == .awaitingConfirmation(confirmation))
        #expect(dispatcher.pendingConfirmation == nil)
        #expect(!dispatcher.isAwaitingConfirmation)
        #expect(performer.performed.isEmpty)
    }

    @Test func quitTwiceWhilePendingCancelsOnSecondStroke() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        #expect(dispatcher.dispatch(quit) == .awaitingConfirmation(confirmation))
        #expect(dispatcher.dispatch(quit) == .confirmationCancelled)
        #expect(dispatcher.pendingConfirmation == nil)
        #expect(performer.performed.isEmpty)
    }

    @Test func previewWhilePendingDoesNotClearState() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        dispatcher.dispatch(quit)
        #expect(dispatcher.isAwaitingConfirmation)
        #expect(dispatcher.preview(confirmation) == .enabled(.builtIn(.quitApp)))
        #expect(dispatcher.preview(Gesture(.left)) == .confirmationCancelled)
        #expect(dispatcher.pendingConfirmation == confirmation)
        #expect(performer.performed.isEmpty)
    }

    @Test func changeCallbackFiresOnConfirmCancelAndDisable() {
        let dispatcher = quitDispatcher(performer: RecordingPerformer())
        let changes = ChangeRecorder()
        dispatcher.onPendingConfirmationChange = { changes.record($0) }
        dispatcher.dispatch(quit)
        dispatcher.dispatch(confirmation)
        dispatcher.dispatch(quit)
        dispatcher.dispatch(Gesture(.left))
        dispatcher.dispatch(quit)
        dispatcher.apply(GestoSettings(quitConfirmation: QuitConfirmation(isEnabled: false)))
        #expect(changes.values == [confirmation, nil, confirmation, nil, confirmation, nil])
    }

    @Test func quitGestureEqualToConfirmationQuitsOnSecondStroke() {
        let performer = RecordingPerformer()
        let dispatcher = quitDispatcher(performer: performer)
        dispatcher.apply(GestoSettings(quitConfirmation: QuitConfirmation(gesture: quit)))
        #expect(dispatcher.dispatch(quit) == .awaitingConfirmation(quit))
        #expect(dispatcher.dispatch(quit) == .enabled(.builtIn(.quitApp)))
        #expect(performer.performed == [.builtIn(.quitApp)])
    }

    @Test func pendingResolutionsHaveNoActionToPerform() {
        #expect(ActionResolution.awaitingConfirmation(confirmation).actionToPerform == nil)
        #expect(ActionResolution.confirmationCancelled.actionToPerform == nil)
        #expect(ActionResolution.awaitingConfirmation(confirmation).description == "quitApp (awaiting confirmation)")
        #expect(ActionResolution.confirmationCancelled.description == "confirmation cancelled")
    }
}

/// Records every value the pending-confirmation callback reports.
@MainActor
private final class ChangeRecorder {
    private(set) var values: [Gesture?] = []

    func record(_ value: Gesture?) {
        values.append(value)
    }
}
