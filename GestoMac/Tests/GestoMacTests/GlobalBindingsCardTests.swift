import Foundation
import GestoCore
import Testing
@testable import Gesto

@MainActor
@Suite("Global bindings cards")
struct GlobalBindingsCardTests {
    private struct Fixture {
        let settings: SettingsModel
        let source: FakeGestureCaptureSource
        let model: GlobalBindingsSettingsModel
    }

    private func makeFixture() -> Fixture {
        let storage = InMemorySettingsStorage()
        let settings = SettingsModel(store: SettingsStore(storage: storage))
        let source = FakeGestureCaptureSource()
        source.canCapture = true
        let controller = GestureCaptureController()
        controller.attach(source)
        let model = GlobalBindingsSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: controller,
            appPicker: FakeApplicationPicker()
        )
        return Fixture(settings: settings, source: source, model: model)
    }

    private func card(_ model: GlobalBindingsSettingsModel, _ gesture: Gesture) throws -> GlobalBindingsSettingsModel.Card {
        try #require(model.cards.first { $0.row.gesture == gesture })
    }

    @Test("a standard card removes on its corner button")
    func standardCardRemoves() throws {
        let f = makeFixture()
        #expect(try card(f.model, Gesture(.left)).cornerAction == .remove)
    }

    @Test("a changed default gesture resets on its corner button")
    func changedCardResets() throws {
        let f = makeFixture()
        f.settings.setGlobalBinding(.builtIn(.forward), for: Gesture(.left), defaults: .globalDefaults)
        #expect(try card(f.model, Gesture(.left)).cornerAction == .resetToDefault)
    }

    @Test("a removed default gesture resets and has no menu")
    func removedCardResetsWithoutMenu() throws {
        let f = makeFixture()
        f.model.removeBinding(for: Gesture(.left))
        let removed = try card(f.model, Gesture(.left))
        #expect(removed.row.state == .removed)
        #expect(removed.cornerAction == .resetToDefault)
        #expect(removed.menuSelection == nil)
    }

    @Test("an added gesture removes on its corner button")
    func addedCardRemoves() throws {
        let f = makeFixture()
        f.settings.setGlobalBinding(.builtIn(.back), for: Gesture(.left, .down, .left), defaults: .globalDefaults)
        let added = try card(f.model, Gesture(.left, .down, .left))
        #expect(added.row.state == .added)
        #expect(added.cornerAction == .remove)
    }

    @Test("cards keep the order of the rows")
    func cardsMatchRows() {
        let f = makeFixture()
        #expect(f.model.cards.map(\.id) == f.model.rows.map(\.id))
    }

    @Test("card names are readable")
    func cardNameIsReadable() throws {
        let f = makeFixture()
        #expect(try card(f.model, Gesture(.up, .left)).gestureName == "Hoch, dann links")
    }

    @Test("a disabled action shows Deaktiviert in the menu")
    func disabledActionShowsMenuEntry() throws {
        let f = makeFixture()
        f.settings.setAction(.back, enabled: false)
        let disabled = try card(f.model, Gesture(.left))
        #expect(disabled.isActionDisabled)
        #expect(disabled.menuSelection == .disabled)
        #expect(disabled.menuTitle == GlobalBindingsSettingsModel.disabledMenuLabel(actionTitle: disabled.row.actionTitle))
        #expect(disabled.accessibilityLabel.hasSuffix(", deaktiviert"))
    }

    @Test("choosing Deaktiviert disables the action")
    func selectingDisabledDisablesAction() {
        let f = makeFixture()
        f.model.selectMenuItem(.disabled, for: Gesture(.left))
        #expect(f.settings.isActionEnabled(.back) == false)
    }

    @Test("choosing the current action again re-enables it")
    func selectingCurrentActionReenables() {
        let f = makeFixture()
        f.settings.setAction(.back, enabled: false)
        f.model.selectMenuItem(.action(.builtIn(.back)), for: Gesture(.left))
        #expect(f.settings.isActionEnabled(.back))
    }

    @Test("choosing an action already bound elsewhere asks for confirmation")
    func selectingBoundActionAsksForDuplicate() {
        let f = makeFixture()
        f.model.selectMenuItem(.action(.builtIn(.forward)), for: Gesture(.left))
        #expect(f.model.pendingDuplicate != nil)
    }

    @Test("system cards have no Deaktiviert entry")
    func systemCardHasNoDisabledEntry() throws {
        let f = makeFixture()
        let gesture = Gesture(.right, .right, .left)
        f.settings.setGlobalBinding(.system(.volumeUp), for: gesture, defaults: .globalDefaults)
        let system = try card(f.model, gesture)
        #expect(system.row.switchableAction == nil)
        f.model.selectMenuItem(.disabled, for: gesture)
        #expect(f.settings.settings.disabledActions.isEmpty)
    }

    @Test("corner reset clears the override")
    func cornerResetClearsOverride() throws {
        let f = makeFixture()
        f.settings.setGlobalBinding(.builtIn(.forward), for: Gesture(.left), defaults: .globalDefaults)
        f.model.performCornerAction(.resetToDefault, for: Gesture(.left))
        #expect(try card(f.model, Gesture(.left)).row.state == .standard)
    }

    @Test("corner remove turns a standard card into a removed one")
    func cornerRemoveRemovesStandardCard() throws {
        let f = makeFixture()
        f.model.performCornerAction(.remove, for: Gesture(.left))
        #expect(try card(f.model, Gesture(.left)).row.state == .removed)
    }

    @Test("accessibility label names the card and its shortcut")
    func accessibilityLabelFormat() throws {
        let f = makeFixture()
        let standard = try card(f.model, Gesture(.left))
        #expect(standard.accessibilityLabel.hasPrefix("Links: "))
        #expect(!standard.accessibilityLabel.contains("deaktiviert"))
    }

    @Test("menu and corner actions do nothing while recording")
    func actionsAreIgnoredWhileRecording() {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(Gesture(.up, .left)))
        f.model.selectMenuItem(.disabled, for: Gesture(.left))
        f.model.performCornerAction(.remove, for: Gesture(.left))
        #expect(f.settings.isActionEnabled(.back))
        #expect(f.model.rows.contains { $0.gesture == Gesture(.left) && $0.state == .standard })
        f.model.cancelRecording()
    }

    @Test("removing a standard gesture asks first")
    func removingStandardAsksFirst() throws {
        let f = makeFixture()
        let standard = try card(f.model, Gesture(.left))
        #expect(GlobalBindingsSettingsModel.cornerActionNeedsConfirmation(.remove, for: standard.row))
    }

    @Test("resetting a changed gesture asks first")
    func resettingChangedAsksFirst() throws {
        let f = makeFixture()
        f.settings.setGlobalBinding(.builtIn(.forward), for: Gesture(.left), defaults: .globalDefaults)
        let changed = try card(f.model, Gesture(.left))
        #expect(GlobalBindingsSettingsModel.cornerActionNeedsConfirmation(.resetToDefault, for: changed.row))
    }

    @Test("removing an added gesture asks first")
    func removingAddedAsksFirst() throws {
        let f = makeFixture()
        f.settings.setGlobalBinding(.builtIn(.back), for: Gesture(.left, .down, .left), defaults: .globalDefaults)
        let added = try card(f.model, Gesture(.left, .down, .left))
        #expect(GlobalBindingsSettingsModel.cornerActionNeedsConfirmation(.remove, for: added.row))
    }

    @Test("restoring a removed default needs no confirmation")
    func restoringRemovedDoesNotAsk() throws {
        let f = makeFixture()
        f.model.removeBinding(for: Gesture(.left))
        let removed = try card(f.model, Gesture(.left))
        #expect(!GlobalBindingsSettingsModel.cornerActionNeedsConfirmation(.resetToDefault, for: removed.row))
    }
}
