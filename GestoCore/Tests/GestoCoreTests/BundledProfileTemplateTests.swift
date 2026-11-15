import Foundation
import Testing
@testable import GestoCore

@Suite("BundledProfile templates")
struct BundledProfileTemplateTests {
    private static let sampleJSON = """
    {
      "formatVersion": 1,
      "bundleIdentifier": "com.example.browser",
      "bindings": [
        { "gesture": ["up", "left"], "title": "Previous Tab", "shortcut": { "key": "leftArrow", "modifiers": ["option", "command"] } },
        { "gesture": ["right", "up"], "title": "New Tab", "shortcut": { "key": "t", "modifiers": ["command"] } },
        { "gesture": ["left", "down"], "title": "Close All Tabs", "shortcut": { "key": "w", "modifiers": ["option", "command"] }, "enabled": false },
        { "gesture": ["down", "left"], "title": "Stop Loading", "shortcut": { "key": "escape", "modifiers": [] }, "enabled": false }
      ]
    }
    """

    private func makeBase(json: String = sampleJSON) throws -> BundledProfileBase {
        let result = ProfileDecoder.decode(Data(json.utf8), source: "browser.json")
        #expect(result.errors.isEmpty)
        let profile = try #require(result.profile)
        return BundledProfileBase(profile)
    }

    @Test func baseSeparatesTemplateReferences() throws {
        let base = try makeBase()
        #expect(base.references == [
            Gesture(.up, .left): .profileShortcut(title: "Previous Tab"),
            Gesture(.right, .up): .profileShortcut(title: "New Tab"),
        ])
        #expect(base.templateReferences == [
            Gesture(.left, .down): .profileShortcut(title: "Close All Tabs"),
            Gesture(.down, .left): .profileShortcut(title: "Stop Loading"),
        ])
        #expect(base.shortcutTitles == ["Previous Tab", "New Tab", "Stop Loading", "Close All Tabs"])
    }

    @Test func activeTitleWinsOverTemplateTitle() throws {
        let json = """
        {
          "formatVersion": 1,
          "bundleIdentifier": "com.example.browser",
          "bindings": [
            { "gesture": ["up", "left"], "title": "Shared", "shortcut": { "key": "a", "modifiers": ["command"] } },
            { "gesture": ["down", "left"], "title": "Shared", "shortcut": { "key": "b", "modifiers": ["command"] }, "enabled": false }
          ]
        }
        """
        let base = try makeBase(json: json)
        let activeKeys = try #require(KeyCombination(key: "a", modifiers: [.command]))
        #expect(base.shortcuts["Shared"] == CustomAction(title: "Shared", keys: activeKeys))
        #expect(base.shortcutTitles == ["Shared"])
    }

    @Test func inactiveTemplateEntry() throws {
        let base = try makeBase()
        let settings = GestoSettings()
        let entry = settings.bundledProfileEntries(base).first { $0.gesture == Gesture(.left, .down) }
        #expect(entry == BundledProfileBindingEntry(
            gesture: Gesture(.left, .down),
            reference: nil,
            origin: .template(.profileShortcut(title: "Close All Tabs"))
        ))
    }

    @Test func inactiveTemplateNotEffective() throws {
        let base = try makeBase()
        let settings = GestoSettings()
        let profile = try #require(settings.bundledActionProfile(base))
        #expect(profile.bindings.action(for: Gesture(.left, .down)) == nil)
        #expect(!profile.unbound.contains(Gesture(.left, .down)))
    }

    @Test func activateTemplate() throws {
        let base = try makeBase()
        var settings = GestoSettings()
        let templateGesture = Gesture(.left, .down)

        let activated = settings.activateBundledTemplate(for: templateGesture, base: base)
        #expect(activated)
        #expect(settings.appProfiles.first?.bindingOverrides[templateGesture] == .bound(.profileShortcut(title: "Close All Tabs")))

        let entry = settings.bundledProfileEntries(base).first { $0.gesture == templateGesture }
        #expect(entry == BundledProfileBindingEntry(
            gesture: templateGesture,
            reference: .profileShortcut(title: "Close All Tabs"),
            origin: .added
        ))

        let catalog = settings.profileCatalog(global: ActionBindings(.globalDefaults), bundled: [base])
        let closeAllKeys = try #require(KeyCombination(key: "w", modifiers: [.option, .command]))
        #expect(catalog.bindings(forBundleIdentifier: "com.example.browser").action(for: templateGesture) == .custom(CustomAction(title: "Close All Tabs", keys: closeAllKeys)))

        let secondActivation = settings.activateBundledTemplate(for: templateGesture, base: base)
        #expect(!secondActivation)
        let unknownActivation = settings.activateBundledTemplate(for: Gesture(.up), base: base)
        #expect(!unknownActivation)
    }

    @Test func removingActivatedTemplateRestoresTemplate() throws {
        let base = try makeBase()
        var settings = GestoSettings()
        let templateGesture = Gesture(.left, .down)

        let activated = settings.activateBundledTemplate(for: templateGesture, base: base)
        #expect(activated)
        let removed = settings.setBundledProfileBinding(nil, for: templateGesture, base: base)
        #expect(removed)
        #expect(settings.appProfiles.isEmpty)

        let entry = settings.bundledProfileEntries(base).first { $0.gesture == templateGesture }
        #expect(entry?.origin == .template(.profileShortcut(title: "Close All Tabs")))
        #expect(entry?.reference == nil)
    }

    @Test func factoryResetDeactivatesTemplates() throws {
        let base = try makeBase()
        var settings = GestoSettings()
        let first = settings.activateBundledTemplate(for: Gesture(.left, .down), base: base)
        let second = settings.activateBundledTemplate(for: Gesture(.down, .left), base: base)
        #expect(first)
        #expect(second)

        settings.resetBundledProfile(base)
        #expect(settings.appProfiles.isEmpty)
        let entries = settings.bundledProfileEntries(base)
        #expect(entries.first { $0.gesture == Gesture(.left, .down) }?.origin == .template(.profileShortcut(title: "Close All Tabs")))
        #expect(entries.first { $0.gesture == Gesture(.down, .left) }?.origin == .template(.profileShortcut(title: "Stop Loading")))
    }

    @Test func otherActionOnTemplateGestureIsAdded() throws {
        let base = try makeBase()
        var settings = GestoSettings()
        let templateGesture = Gesture(.left, .down)

        let set = settings.setBundledProfileBinding(.builtIn(.undo), for: templateGesture, base: base)
        #expect(set)
        let entry = settings.bundledProfileEntries(base).first { $0.gesture == templateGesture }
        #expect(entry == BundledProfileBindingEntry(
            gesture: templateGesture,
            reference: .builtIn(.undo),
            origin: .added
        ))
    }

    @Test func handMadeBraveProfileBecomesDiff() throws {
        let braveJSON = """
        {
          "formatVersion": 1,
          "bundleIdentifier": "com.brave.Browser",
          "bindings": [
            { "gesture": ["up", "left"], "title": "Previous Tab", "shortcut": { "key": "leftArrow", "modifiers": ["option", "command"] } },
            { "gesture": ["up", "right"], "title": "Next Tab", "shortcut": { "key": "rightArrow", "modifiers": ["option", "command"] } },
            { "gesture": ["left", "up"], "title": "Reload", "shortcut": { "key": "r", "modifiers": ["command"] } },
            { "gesture": ["left", "right"], "title": "Close Tab", "shortcut": { "key": "w", "modifiers": ["command"] } },
            { "gesture": ["right", "left"], "title": "Reopen Closed Tab", "shortcut": { "key": "t", "modifiers": ["shift", "command"] } },
            { "gesture": ["right", "up"], "title": "New Tab", "shortcut": { "key": "t", "modifiers": ["command"] } },
            { "gesture": ["left", "down"], "title": "Close All Tabs", "shortcut": { "key": "w", "modifiers": ["option", "command"] }, "enabled": false },
            { "gesture": ["down", "left"], "title": "Stop Loading", "shortcut": { "key": "escape", "modifiers": [] }, "enabled": false },
            { "gesture": ["right", "down", "left", "up"], "title": "Brave Settings", "shortcut": { "key": ",", "modifiers": ["command"] }, "enabled": false }
          ]
        }
        """
        let base = try makeBase(json: braveJSON)

        let userShortcuts: [(Gesture, String, Character, String, ShortcutModifiers)] = [
            (Gesture(.up, .left), "My Prev Tab", "1", "Previous Tab", .command),
            (Gesture(.up, .right), "My Next Tab", "2", "Next Tab", .command),
            (Gesture(.left, .up), "My Reload", "3", "Reload", .command),
            (Gesture(.left, .right), "My Close Tab", "4", "Close Tab", .command),
            (Gesture(.right, .left), "My Reopen", "5", "Reopen Closed Tab", .command),
        ]

        var storedUserShortcuts: [UserShortcut] = []
        var overrides: [Gesture: BindingOverride] = [:]
        for (index, (gesture, title, key, _, modifiers)) in userShortcuts.enumerated() {
            let keys = try #require(KeyCombination(key: key, modifiers: modifiers))
            let shortcut = try #require(UserShortcut(id: "u-\(index)", title: title, keys: keys))
            storedUserShortcuts.append(shortcut)
            overrides[gesture] = .bound(.userShortcut(id: shortcut.id))
        }

        let storedProfile = try #require(StoredAppProfile(
            bundleIdentifier: "com.brave.Browser",
            name: "Brave Browser",
            bindingOverrides: overrides,
            isEnabled: true
        ))
        let settings = GestoSettings(
            userShortcuts: storedUserShortcuts,
            appProfiles: [storedProfile]
        )

        let entries = settings.bundledProfileEntries(base)
        for (gesture, _, _, defaultTitle, _) in userShortcuts {
            let entry = entries.first { $0.gesture == gesture }
            let shortcut = try #require(storedUserShortcuts.first { $0.title == entries.first { $0.gesture == gesture }?.reference.flatMap { _ in nil } ?? "" } ?? storedUserShortcuts.first { s in
                if case .userShortcut(let id) = entry?.reference { return id == s.id }
                return false
            })
            #expect(entry?.origin == .changed(default: .profileShortcut(title: defaultTitle)))
            #expect(entry?.reference == .userShortcut(id: shortcut.id))
        }

        let actionProfile = try #require(settings.bundledActionProfile(base))
        let firstKeys = try #require(KeyCombination(key: "1", modifiers: [.command]))
        #expect(actionProfile.bindings.action(for: Gesture(.up, .left)) == .custom(CustomAction(title: "My Prev Tab", keys: firstKeys)))

        #expect(entries.first { $0.gesture == Gesture(.right, .up) }?.origin == .standard)
        #expect(entries.first { $0.gesture == Gesture(.left, .down) }?.origin == .template(.profileShortcut(title: "Close All Tabs")))
        #expect(entries.first { $0.gesture == Gesture(.down, .left) }?.origin == .template(.profileShortcut(title: "Stop Loading")))
        #expect(entries.first { $0.gesture == Gesture(.right, .down, .left, .up) }?.origin == .template(.profileShortcut(title: "Brave Settings")))
        #expect(settings.appProfileActionProfiles(excludingBundleIdentifiers: ["com.brave.Browser"]).isEmpty)

        // Encode/decode roundtrip preserves overrides and name
        let encoded = try JSONEncoder().encode(settings)
        var decoded = try JSONDecoder().decode(GestoSettings.self, from: encoded)
        #expect(decoded.appProfiles.first?.name == "Brave Browser")
        #expect(decoded.appProfiles.first?.bindingOverrides.count == 5)

        // Activating a template keeps the 5 overrides and the stored name
        let templateActivated = decoded.activateBundledTemplate(for: Gesture(.left, .down), base: base)
        #expect(templateActivated)
        #expect(decoded.appProfiles.first?.name == "Brave Browser")
        #expect(decoded.appProfiles.first?.bindingOverrides.count == 6)
    }
}
