import Testing
@testable import GestoCore

@Suite("Help bar selection")
struct HelpBarSelectionTests {
    private static let testDefaults = ActionMap([
        Gesture(.left): .back,
        Gesture(.right): .forward,
        Gesture(.up, .left): .undo,
        Gesture(.up, .right): .redo,
        Gesture(.down, .right): .closeWindow,
        Gesture(.up, .down): .openSettings,
        Gesture(.down): .openAppMenu,
        Gesture(.up, .down, .up, .left): .quitApp,
    ])

    private let globalOrder: [Gesture] = [
        Gesture(.down),
        Gesture(.left),
        Gesture(.right),
        Gesture(.up, .down),
        Gesture(.up, .left),
        Gesture(.up, .right),
        Gesture(.down, .right),
        Gesture(.up, .down, .up, .left),
    ]

    private func editorProfile() -> ActionProfile {
        let bindings = ActionBindings([
            Gesture(.left): .custom(CustomAction(title: "Go Back", keys: KeyCombination(key: "a", modifiers: [.command])!)),
            Gesture(.right, .down): .custom(CustomAction(title: "Run in Terminal", keys: KeyCombination(key: "b", modifiers: [.command])!)),
        ])
        return ActionProfile(bundleIdentifier: "com.example.editor", source: "editor.json", bindings: bindings)
    }

    @Test("global catalog lists enabled globals in hint order")
    func globalCatalogListsEnabledGlobalsInHintOrder() {
        let catalog = ProfileCatalog(global: Self.testDefaults)
        let entries = catalog.helpBarBindings(forBundleIdentifier: "com.unknown.app", disabledActions: [], limit: 12)
        #expect(entries.map(\.gesture) == globalOrder)
    }

    @Test("nil bundle identifier gives globals")
    func nilBundleIdentifierGivesGlobals() {
        let catalog = ProfileCatalog(global: Self.testDefaults)
        let entries = catalog.helpBarBindings(forBundleIdentifier: nil, disabledActions: [], limit: 12)
        #expect(entries.map(\.gesture) == globalOrder)
    }

    @Test("profile entries come first")
    func profileEntriesComeFirst() {
        let catalog = ProfileCatalog(global: Self.testDefaults, profiles: [editorProfile()])
        let entries = catalog.helpBarBindings(forBundleIdentifier: "com.example.editor", disabledActions: [], limit: 12)
        let gestures = entries.map(\.gesture)
        #expect(gestures == [
            Gesture(.left),
            Gesture(.right, .down),
            Gesture(.down),
            Gesture(.right),
            Gesture(.up, .down),
            Gesture(.up, .left),
            Gesture(.up, .right),
            Gesture(.down, .right),
            Gesture(.up, .down, .up, .left),
        ])
        #expect(entries.first?.action == .custom(CustomAction(title: "Go Back", keys: KeyCombination(key: "a", modifiers: [.command])!)))
    }

    @Test("profile lookup is case-insensitive")
    func profileLookupIsCaseInsensitive() {
        let catalog = ProfileCatalog(global: .globalDefaults, profiles: [editorProfile()])
        let lower = catalog.helpBarBindings(forBundleIdentifier: "com.example.editor", disabledActions: [], limit: 12)
        let upper = catalog.helpBarBindings(forBundleIdentifier: "COM.EXAMPLE.EDITOR", disabledActions: [], limit: 12)
        #expect(lower == upper)
    }

    @Test("disabled built-in is excluded")
    func disabledBuiltInIsExcluded() {
        let catalog = ProfileCatalog(global: Self.testDefaults)
        let entries = catalog.helpBarBindings(forBundleIdentifier: nil, disabledActions: [.undo], limit: 12)
        #expect(!entries.map(\.gesture).contains(Gesture(.up, .left)))
        #expect(entries.count == 7)
    }

    @Test("disabled built-in bound by profile is excluded")
    func disabledBuiltInBoundByProfileIsExcluded() {
        let profile = ActionProfile(
            bundleIdentifier: "com.example.editor",
            source: "editor.json",
            bindings: ActionBindings([Gesture(.up, .down): .builtIn(.undo)])
        )
        let catalog = ProfileCatalog(global: Self.testDefaults, profiles: [profile])
        let entries = catalog.helpBarBindings(forBundleIdentifier: "com.example.editor", disabledActions: [.undo], limit: 12)
        #expect(!entries.map(\.gesture).contains(Gesture(.up, .down)))
    }

    @Test("system function globals are included")
    func systemFunctionGlobalsAreIncluded() {
        let systemBindings = ActionBindings.global(
            defaults: Self.testDefaults,
            systemFunctions: [.volumeUp: Gesture(.up, .right, .down)]
        )
        let catalog = ProfileCatalog(global: Self.testDefaults).replacingGlobal(systemBindings)
        let entries = catalog.helpBarBindings(forBundleIdentifier: nil, disabledActions: [], limit: 12)
        // The quit gesture ↑↓↑← (issue #77) is the longest global and therefore last.
        #expect(entries.dropLast().last?.gesture == Gesture(.up, .right, .down))
        #expect(entries.dropLast().last?.action == .system(.volumeUp))
    }

    @Test("limit cuts globals before profile entries")
    func limitCutsGlobalsBeforeProfileEntries() {
        let catalog = ProfileCatalog(global: .globalDefaults, profiles: [editorProfile()])
        let entries = catalog.helpBarBindings(forBundleIdentifier: "com.example.editor", disabledActions: [], limit: 3)
        #expect(entries.map(\.gesture) == [
            Gesture(.left),
            Gesture(.right, .down),
            Gesture(.down),
        ])
    }

    @Test("non-positive limit gives empty", arguments: [0, -1])
    func nonPositiveLimitGivesEmpty(limit: Int) {
        let catalog = ProfileCatalog(global: .globalDefaults)
        #expect(catalog.helpBarBindings(forBundleIdentifier: nil, disabledActions: [], limit: limit).isEmpty)
    }
}

/// The help bar shows ↓→↓ only where a function menu would open (issue #318).
@Suite("Help bar: function menu")
struct FunctionMenuHelpBarTests {
    private static let defaults = ActionMap([
        Gesture(.down): .openAppMenu,
        Gesture(.down, .right, .down): .appFunctionMenu,
    ])
    private static let functionGesture = Gesture(.down, .right, .down)

    private static func profile(menu: [FunctionMenuEntry]?, custom: Bool = false) -> ActionProfile {
        var bindings: [Gesture: BoundAction] = [:]
        if custom {
            bindings[Gesture(.left)] = .custom(CustomAction(title: "Reply", keys: KeyCombination(key: "r", modifiers: [.command])!))
        }
        return ActionProfile(bundleIdentifier: "com.example.mail", source: "mail.json", bindings: ActionBindings(bindings), menu: menu)
    }

    private static func gestures(_ catalog: ProfileCatalog, _ bundleIdentifier: String) -> [Gesture] {
        catalog.helpBarBindings(forBundleIdentifier: bundleIdentifier, disabledActions: [], limit: 12).map(\.gesture)
    }

    @Test func functionMenuHiddenForAppWithoutMenu() {
        let catalog = ProfileCatalog(global: Self.defaults)
        #expect(!Self.gestures(catalog, "com.unknown.app").contains(Self.functionGesture))
    }

    @Test func functionMenuShownForProfileWithMenu() {
        let menu = [FunctionMenuEntry(title: "New Message", icon: nil, keys: KeyCombination(key: "n", modifiers: [.command])!)]
        let catalog = ProfileCatalog(global: Self.defaults, profiles: [Self.profile(menu: menu)])
        #expect(Self.gestures(catalog, "com.example.mail").contains(Self.functionGesture))
    }

    @Test func functionMenuShownForFallbackShortcuts() {
        let catalog = ProfileCatalog(global: Self.defaults, profiles: [Self.profile(menu: nil, custom: true)])
        #expect(Self.gestures(catalog, "com.example.mail").contains(Self.functionGesture))
    }

    @Test func functionMenuHiddenForExplicitEmptyMenu() {
        let catalog = ProfileCatalog(global: Self.defaults, profiles: [Self.profile(menu: [], custom: true)])
        #expect(!Self.gestures(catalog, "com.example.mail").contains(Self.functionGesture))
    }
}
