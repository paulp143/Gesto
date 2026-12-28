import Foundation
import Testing
@testable import GestoCore

/// Settings files written by earlier releases (issue #271). The files live in `CompatibilityFixtures/settings`
/// and are never edited, only added (see dev-docs/public-interface.md §2).
@Suite("Settings compatibility")
struct SettingsCompatibilityTests {
    /// One release generation that wrote settings files, oldest first.
    enum WriterGeneration: String, CaseIterable, Sendable {
        case v0_0_4 = "v0.0.4"
        case v0_0_8 = "v0.0.8"
        case v0_0_9 = "v0.0.9"
        case v0_5_0 = "v0.5.0"
        case v0_6_0 = "v0.6.0"
        case v0_7_0 = "v0.7.0"
        case v1_1_0 = "v1.1.0"
        case v1_4_0 = "v1.4.0"
        case v1_5_0 = "v1.5.0"
        case v1_7_0 = "v1.7.0"
        case v1_8_0 = "v1.8.0"

        var fixturePath: String { "settings/settings-\(rawValue).json" }

        /// `true` if this generation is `minimum` or newer.
        func isAtLeast(_ minimum: WriterGeneration) -> Bool {
            let all = WriterGeneration.allCases
            guard let index = all.firstIndex(of: self), let minimumIndex = all.firstIndex(of: minimum) else {
                return false
            }
            return index >= minimumIndex
        }
    }

    /// The newest writer generation; its file must equal the current encoder output byte for byte.
    static let latestWriterFixture = "settings/settings-v1.8.0.json"

    /// Files written with default values; they must decode to `GestoSettings.default`.
    static let defaultsFixtures = ["settings/settings-v0.0.4-defaults.json", "settings/settings-v0.7.0-defaults.json"]

    static let notes = LauncherApp(bundleIdentifier: "com.apple.Notes", name: "Notes")!

    /// The value the release `generation` stored, built with today's initializer. Fields that the generation
    /// did not know keep today's defaults, as they do when the file is read.
    static func expected(for generation: WriterGeneration) -> GestoSettings {
        let searchEntries: [SearchMenuEntry]
        if generation.isAtLeast(.v0_0_9) {
            let disabledYouTube = SearchMenuEntry.defaults.map { entry -> SearchMenuEntry in
                guard entry.id == "youtube" else { return entry }
                var disabled = entry
                disabled.isEnabled = false
                return disabled
            }
            let fixture = SearchMenuEntry(
                id: "fixture-search",
                target: .web(SearchWebEngine(name: "Example Search", urlTemplate: "https://search.example.com/?q=%s")!)
            )!
            searchEntries = disabledYouTube + [fixture]
        } else {
            searchEntries = SearchMenuEntry.defaults
        }

        let trigger: GestureTrigger
        if generation == .v0_5_0 {
            trigger = .middleButtonDrag
        } else if generation.isAtLeast(.v0_6_0) {
            trigger = GestureTrigger(key: TriggerKey(code: 105, label: "F13")!, modifiers: [.control])
        } else {
            trigger = .secondaryButtonDrag
        }

        return GestoSettings(
            gesturesEnabled: false,
            disabledActions: [.copy, .closeWindow],
            launcherApps: MenuSlots([
                .up: LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!,
                .left: notes,
            ]),
            helpBarDurationSeconds: 7,
            showsHelpBarOnActivation: false,
            globalBindingOverrides: [
                Gesture(.left): .removed,
                Gesture(.up, .left): .bound(.builtIn(.paste)),
                Gesture(.down, .right): .bound(.builtIn(.hideApp)),
                Gesture(.right, .down): .bound(.userShortcut(id: "fixture-shortcut")),
                Gesture(.left, .right, .up): .bound(.activateApp(notes)),
                Gesture(.left, .down, .up): .bound(.system(.volumeUp)),
            ],
            userShortcuts: [
                UserShortcut(id: "fixture-shortcut", title: "Fixture Shortcut", keys: KeyCombination(key: "k", modifiers: [.command, .shift])!)!,
            ],
            appProfiles: [
                StoredAppProfile(
                    bundleIdentifier: "com.example.editor",
                    name: "Example Editor",
                    bindingOverrides: [Gesture(.down, .up): .bound(.builtIn(.save))]
                )!,
                StoredAppProfile(
                    bundleIdentifier: "com.microsoft.VSCode",
                    name: "Visual Studio Code",
                    bindingOverrides: [
                        Gesture(.down, .up): .removed,
                        Gesture(.up, .down, .right): .bound(.profileShortcut(title: "Reload Window")),
                    ],
                    isEnabled: false
                )!,
            ] + (generation.isAtLeast(.v1_5_0)
                ? [StoredAppProfile(bundleIdentifier: "com.brave.Browser", name: "Brave", isDeleted: true)!]
                : []) + (generation.isAtLeast(.v1_7_0)
                ? [StoredAppProfile(bundleIdentifier: "com.example.browser", name: "Example Browser", isBrowser: true)!]
                : []),
            quitConfirmation: QuitConfirmation(isEnabled: false, gesture: Gesture(.down, .up, .down, .right)),
            liquidGlassEnabled: false,
            checksForUpdates: true,
            collectsStatistics: generation.isAtLeast(.v0_0_8) ? false : true,
            blockedSites: [
                BlockedSiteEntry(site: BlockedSite(host: "example.com")!),
                BlockedSiteEntry(site: BlockedSite(host: "example.org", path: "/news")!),
                BlockedSiteEntry(site: BlockedSite(host: "example.net")!, isPaused: true),
            ],
            blockedApps: [
                BlockedAppEntry(app: LauncherApp(bundleIdentifier: "com.example.game", name: "Example Game")!),
                BlockedAppEntry(app: LauncherApp(bundleIdentifier: "com.example.paused", name: "Paused App")!, isPaused: true),
            ],
            hudPosition: .pointer,
            helpBarPosition: .screen(RelativePoint(x: 250, y: 100)),
            trailStyle: TrailStyle(width: 7, color: .rgb(0x3584E4)),
            // Every field differs from its default (glow is off by default since issue #304), so all three are written.
            trailEffects: generation.isAtLeast(.v1_1_0)
                ? TrailEffects(showsGlow: true, showsArrow: false, arrowScalePercent: 150)
                : .default,
            directionTolerance: 35,
            gestureTrigger: trigger,
            secondGestureTrigger: generation.isAtLeast(.v1_8_0) ? GestureTrigger(holding: [.control, .option])! : nil,
            searchMenuEntries: searchEntries,
            languagePreference: generation.isAtLeast(.v0_7_0) ? .english : .system,
            linuxSiteBlockingEnabled: generation.isAtLeast(.v1_4_0)
        )
    }

    @Test(arguments: WriterGeneration.allCases)
    func decodesEveryWriterGeneration(_ generation: WriterGeneration) throws {
        let decoded = GestoSettings.decoded(from: try CompatibilityFixtureFiles.data(generation.fixturePath))
        #expect(decoded == Self.expected(for: generation))
        // Guards against a silent fallback to the defaults for the whole file (GestoSettings.swift:540-547).
        #expect(decoded != .default)
    }

    @Test(arguments: defaultsFixtures)
    func defaultsFilesDecodeToDefault(_ path: String) throws {
        let decoded = GestoSettings.decoded(from: try CompatibilityFixtureFiles.data(path))
        #expect(decoded == .default)
    }

    @Test(arguments: WriterGeneration.allCases)
    func effectiveBindingsAreStable(_ generation: WriterGeneration) throws {
        let settings = GestoSettings.decoded(from: try CompatibilityFixtureFiles.data(generation.fixturePath))
        let defaults = ActionMap.globalDefaults
        #expect(settings.globalReference(for: Gesture(.left), defaults: defaults) == nil)
        #expect(settings.globalReference(for: Gesture(.up, .left), defaults: defaults) == .builtIn(.paste))
        #expect(settings.globalReference(for: Gesture(.down, .right), defaults: defaults) == .builtIn(.hideApp))
        #expect(settings.globalReference(for: Gesture(.right, .down), defaults: defaults) == .userShortcut(id: "fixture-shortcut"))
        #expect(settings.globalReference(for: Gesture(.left, .right, .up), defaults: defaults) == .activateApp(Self.notes))
        #expect(settings.globalReference(for: Gesture(.left, .down, .up), defaults: defaults) == .system(.volumeUp))
        // A gesture the file does not mention keeps today's default.
        let untouched = Gesture(.up, .down, .up, .left)
        #expect(
            settings.globalReference(for: untouched, defaults: defaults)
                == GestoSettings.default.globalReference(for: untouched, defaults: defaults)
        )
    }

    @Test(arguments: WriterGeneration.allCases)
    func roundTripIsStable(_ generation: WriterGeneration) throws {
        let decoded = GestoSettings.decoded(from: try CompatibilityFixtureFiles.data(generation.fixturePath))
        let again = GestoSettings.decoded(from: try decoded.encodedData())
        #expect(again == decoded)
    }

    @Test func latestWriterIsReproducedByteForByte() throws {
        let stored = try CompatibilityFixtureFiles.data(Self.latestWriterFixture)
        let current = try Self.expected(for: .v1_8_0).encodedData()
        #expect(
            current == stored,
            Comment(rawValue: "The settings writer changed: add settings-vNEXT.json and move latestWriterFixture (dev-docs/public-interface.md §2). Current output: \(String(decoding: current, as: UTF8.self))")
        )
    }
}
