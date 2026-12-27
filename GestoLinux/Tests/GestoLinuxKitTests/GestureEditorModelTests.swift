import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Gesture editor model")
struct GestureEditorModelTests {
    private static let defaults = LinuxActionMap.defaults
    private let free = Gesture(.up, .up)

    private func model(_ mode: GestureEditorModel.Mode = .add, _ settings: GestoSettings = .default) -> GestureEditorModel {
        GestureEditorModel(scope: .global, mode: mode, settings: settings)
    }

    private func index(of reference: ActionReference, in model: GestureEditorModel) throws -> Int {
        try #require(model.choices.firstIndex { $0.reference == reference })
    }

    /// Enters the gesture with the direction buttons.
    private func enter(_ gesture: Gesture, into model: inout GestureEditorModel) {
        for direction in gesture.directions { model.append(direction) }
    }

    private func shortcut(_ key: Character, title: String) throws -> RecordedShortcut {
        RecordedShortcut(keys: try #require(KeyCombination(key: key, modifiers: .control)), suggestedTitle: title)
    }

    @Test func theChoicesAreWhatLinuxCanPerform() {
        let titles = model().choices.map(\.title)
        #expect(titles.contains("Kopieren"))
        #expect(!titles.contains(ActionTitles.title(for: GestureAction.hideApp)))
        #expect(model().choices.allSatisfy { !$0.title.isEmpty })
    }

    @Test func aNewGestureNeedsAGestureAndAnAction() throws {
        var model = model()
        #expect(!model.canSave)
        model.choose(try index(of: .builtIn(.copy), in: model))
        #expect(!model.canSave)
        enter(free, into: &model)
        #expect(model.canSave)
    }

    @Test func savingAddsTheBinding() throws {
        var model = model()
        enter(free, into: &model)
        model.choose(try index(of: .builtIn(.copy), in: model))
        var settings = GestoSettings.default
        #expect(model.save(shortcutTitle: "", in: &settings) == .saved)
        #expect(settings.globalReference(for: free, defaults: Self.defaults) == .builtIn(.copy))
    }

    @Test func aTakenGestureIsRefusedAndNothingChanges() throws {
        var model = model()
        enter(Gesture(.left), into: &model)
        model.choose(try index(of: .builtIn(.copy), in: model))
        var settings = GestoSettings.default
        #expect(model.save(shortcutTitle: "", in: &settings)
            == .refused(message: "← ist bereits belegt mit „Zurück“. Nichts wurde geändert."))
        #expect(settings == .default)
    }

    /// Something else bound it while the dialog was open: the check is against the settings handed to `save`.
    @Test func aGestureBoundWhileTheDialogWasOpenIsRefused() throws {
        var model = model()
        enter(free, into: &model)
        model.choose(try index(of: .builtIn(.copy), in: model))
        var settings = GestoSettings.default
        settings.setGlobalBinding(.builtIn(.paste), for: free, defaults: Self.defaults)
        let before = settings
        #expect(model.save(shortcutTitle: "", in: &settings) != .saved)
        #expect(settings == before)
    }

    @Test func aBindingLinuxCannotShowCountsAsFree() throws {
        var settings = GestoSettings.default
        settings.setGlobalBinding(.builtIn(.hideApp), for: free, defaults: Self.defaults)
        var model = model(.add, settings)
        enter(free, into: &model)
        model.choose(try index(of: .builtIn(.copy), in: model))
        #expect(model.save(shortcutTitle: "", in: &settings) == .saved)
        #expect(settings.globalReference(for: free, defaults: Self.defaults) == .builtIn(.copy))
    }

    @Test func changingPreselectsTheAction() throws {
        let model = model(.change(Gesture(.left)))
        #expect(model.gesture == Gesture(.left))
        let back = try index(of: .builtIn(.back), in: model)
        #expect(model.selectedChoice == back)
        #expect(model.windowTitle == "Geste ändern")
    }

    @Test func changingTheGestureMovesTheBinding() {
        var model = model(.change(Gesture(.left)))
        model.removeLast()
        enter(free, into: &model)
        var settings = GestoSettings.default
        #expect(model.save(shortcutTitle: "", in: &settings) == .saved)
        #expect(settings.globalReference(for: free, defaults: Self.defaults) == .builtIn(.back))
        #expect(settings.globalReference(for: Gesture(.left), defaults: Self.defaults) == nil)
    }

    @Test func changingOnlyTheActionKeepsTheGesture() throws {
        var model = model(.change(Gesture(.left)))
        model.choose(try index(of: .builtIn(.copy), in: model))
        var settings = GestoSettings.default
        #expect(model.save(shortcutTitle: "", in: &settings) == .saved)
        #expect(settings.globalReference(for: Gesture(.left), defaults: Self.defaults) == .builtIn(.copy))
    }

    @Test func aSwitchedOffActionIsNamedAndTurnedOn() throws {
        var settings = GestoSettings.default
        settings.setAction(.copy, enabled: false)
        var model = model(.add, settings)
        enter(free, into: &model)
        model.choose(try index(of: .builtIn(.copy), in: model))
        #expect(model.note == "Diese Aktion ist ausgeschaltet. Speichern schaltet sie ein.")
        #expect(model.save(shortcutTitle: "", in: &settings) == .saved)
        #expect(settings.isActionEnabled(.copy))
    }

    @Test func aRecordedShortcutBecomesAUserShortcut() throws {
        var model = model()
        enter(free, into: &model)
        model.record(try shortcut("k", title: "Strg+K"))
        #expect(model.canSave)
        var settings = GestoSettings.default
        #expect(model.save(shortcutTitle: "  ", in: &settings) == .saved)
        let added = try #require(settings.userShortcuts.first)
        #expect(added.title == "Strg+K")
        #expect(settings.globalReference(for: free, defaults: Self.defaults) == .userShortcut(id: added.id))
    }

    @Test func theNameIsLimitedToFortyCharacters() throws {
        var model = model()
        enter(free, into: &model)
        model.record(try shortcut("k", title: "Strg+K"))
        var settings = GestoSettings.default
        _ = model.save(shortcutTitle: String(repeating: "a", count: 60), in: &settings)
        #expect(settings.userShortcuts.first?.title.count == UserShortcut.maximumTitleLength)
    }

    @Test func choosingAnActionDiscardsTheRecording() throws {
        var model = model()
        model.record(try shortcut("k", title: "Strg+K"))
        model.choose(try index(of: .builtIn(.copy), in: model))
        #expect(model.recorded == nil)
    }

    @Test func replacingAShortcutDropsTheUnusedOne() throws {
        var settings = GestoSettings.default
        settings.addUserShortcut(title: "Old", keys: try shortcut("o", title: "Old").keys, id: "old")
        settings.setGlobalBinding(.userShortcut(id: "old"), for: free, defaults: Self.defaults)
        var model = model(.change(free), settings)
        model.choose(try index(of: .builtIn(.copy), in: model))
        #expect(model.save(shortcutTitle: "", in: &settings) == .saved)
        #expect(settings.userShortcuts.isEmpty)
    }

    @Test func aDrawnStrokeReplacesTheGesture() {
        var model = model()
        model.draw(.began, x: 0, y: 0)
        model.draw(.moved, x: 90, y: 0)
        #expect(model.displayedGesture == Gesture(.right))
        model.draw(.ended, x: 90, y: 0)
        #expect(model.gesture == Gesture(.right))
    }

    @Test func aStrokeThatIsNotRecognizedKeepsTheGesture() {
        var model = model(.change(Gesture(.left)))
        model.draw(.began, x: 0, y: 0)
        model.draw(.ended, x: 1, y: 1)
        #expect(model.gesture == Gesture(.left))
        #expect(model.message == "Nicht erkannt, bitte noch einmal zeichnen.")
        model.draw(.began, x: 0, y: 0)
        #expect(model.message == nil)
    }

    @Test func aCancelledStrokeShowsTheGestureAgain() {
        var model = model(.change(Gesture(.left)))
        model.draw(.began, x: 0, y: 0)
        model.draw(.moved, x: 0, y: 90)
        model.draw(.cancelled, x: 0, y: 0)
        #expect(model.displayedGesture == Gesture(.left))
    }

    @Test func inAProfileTheGlobalGestureIsOnlyANote() throws {
        var settings = GestoSettings.default
        settings.createAppProfile(LauncherApp(bundleIdentifier: "org.example.a", name: "A")!, bundled: [])
        var model = GestureEditorModel(
            scope: .ownProfile(bundleIdentifier: "org.example.a"), mode: .add, settings: settings)
        model.append(.left)
        model.choose(try index(of: .builtIn(.copy), in: model))
        #expect(model.note == "ersetzt global: Zurück")
        #expect(model.save(shortcutTitle: "", in: &settings) == .saved)
        #expect(settings.appProfileReference(for: Gesture(.left), bundleIdentifier: "org.example.a") == .builtIn(.copy))
    }

    @Test func aBundledProfileOffersItsOwnShortcuts() throws {
        let base = try #require(
            try ProfileCatalog.load(LinuxProfilesTests.files(), global: Self.defaults).catalog.profiles
                .map { BundledProfileBase($0) }.first { $0.bundleIdentifier == "firefox" })
        let model = GestureEditorModel(scope: .bundledProfile(base), mode: .change(Gesture(.up, .left)), settings: .default)
        let previous = try index(of: .profileShortcut(title: "Previous Tab"), in: model)
        #expect(model.selectedChoice == previous)
    }

    // MARK: Profiles that cannot be stored

    private static let spaced = BundledProfileBase(ActionProfile(
        bundleIdentifier: "my app", source: "a.json", bindings: ActionBindings([Gesture(.up): .builtIn(.copy)])))

    private func refusedMessage(_ scope: GestureScope, _ settings: inout GestoSettings) throws -> Bool {
        var model = GestureEditorModel(scope: scope, mode: .add, settings: settings)
        model.append(.down)
        model.record(try shortcut("k", title: "Strg+K"))
        if case .refused = model.save(shortcutTitle: "", in: &settings) { return true }
        return false
    }

    @Test func aProfileWithASpaceInItsIdentifierRefusesAndStoresNothing() throws {
        var settings = GestoSettings.default
        let refused = try refusedMessage(.bundledProfile(Self.spaced), &settings)
        #expect(refused)
        #expect(settings == .default)
    }

    @Test func aProfileDeletedWhileTheDialogWasOpenRefusesAndStoresNothing() throws {
        var settings = GestoSettings.default
        settings.deleteBundledProfile(Self.spaced)
        let base = BundledProfileBase(ActionProfile(
            bundleIdentifier: "com.example.a", source: "a.json", bindings: ActionBindings([Gesture(.up): .builtIn(.copy)])))
        settings.deleteBundledProfile(base)
        let before = settings
        let refused = try refusedMessage(.bundledProfile(base), &settings)
        #expect(refused)
        #expect(settings == before)
    }

    @Test func anOwnProfileThatIsGoneRefuses() throws {
        var settings = GestoSettings.default
        let refused = try refusedMessage(.ownProfile(bundleIdentifier: "com.example.gone"), &settings)
        #expect(refused)
        #expect(settings == .default)
    }
}
