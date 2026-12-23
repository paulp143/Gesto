import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Settings pane models")
struct SettingsPaneModelsTests {
    private static let defaults = LinuxActionMap.defaults

    private static func rows(_ settings: GestoSettings) -> [GestureRow] {
        GesturesPaneModel.rows(settings, defaults: defaults)
    }

    private static func row(for gesture: Gesture, in rows: [GestureRow]) -> GestureRow? {
        rows.first { $0.gesture == gesture }
    }

    private static func bases() throws -> [BundledProfileBase] {
        try ProfileCatalog.load(LinuxProfilesTests.files(), global: defaults).catalog.profiles.map(BundledProfileBase.init)
    }

    // MARK: Gestures

    @Test func rowsListEveryLinuxDefaultInHintOrder() {
        let rows = Self.rows(.default)
        #expect(rows.count == Self.defaults.allReferences.count)
        #expect(rows.first?.gesture == Gesture(.left))
        let sorted = rows.map(\.gesture).sorted { Gesture.precedesInHints($0, $1) }
        #expect(rows.map(\.gesture) == sorted)
        #expect(rows.allSatisfy { !$0.title.isEmpty && !$0.arrows.isEmpty })
    }

    @Test func rowsOfDefaultsAreNeitherChangedNorSwitchedOff() {
        for row in Self.rows(.default) {
            #expect(!row.isChanged, "\(row.arrows)")
            #expect(row.isEnabled, "\(row.arrows)")
        }
    }

    @Test func rowReflectsASwitchedOffAction() {
        var settings = GestoSettings.default
        settings.setAction(.back, enabled: false)
        let row = Self.row(for: Gesture(.left), in: Self.rows(settings))
        #expect(row?.isEnabled == false)
        #expect(row?.action == .back)
        #expect(row?.isChanged == false)
    }

    @Test func rowReflectsAChangedBinding() {
        var settings = GestoSettings.default
        settings.setGlobalBinding(.builtIn(.forward), for: Gesture(.left), defaults: Self.defaults)
        let row = Self.row(for: Gesture(.left), in: Self.rows(settings))
        #expect(row?.title == "Vorwärts")
        #expect(row?.isChanged == true)
    }

    @Test func addedGestureShowsAsChanged() {
        var settings = GestoSettings.default
        let gesture = Gesture(.up, .up)
        settings.setGlobalBinding(.builtIn(.copy), for: gesture, defaults: Self.defaults)
        let rows = Self.rows(settings)
        #expect(Self.row(for: gesture, in: rows)?.isChanged == true)
        #expect(rows.count == Self.defaults.allReferences.count + 1)
    }

    /// Something Linux cannot do (hide app has no shortcut here) is not offered, even if the settings file
    /// binds it, for example after a copy from a Mac.
    @Test func unperformableBindingsAreSkipped() {
        var settings = GestoSettings.default
        let gesture = Gesture(.up, .up, .up)
        settings.setGlobalBinding(.builtIn(.hideApp), for: gesture, defaults: Self.defaults)
        #expect(Self.row(for: gesture, in: Self.rows(settings)) == nil)
    }

    /// A removed default stays listed so that it can be restored.
    @Test func removedDefaultIsListedAsRemoved() {
        var settings = GestoSettings.default
        settings.setGlobalBinding(nil, for: Gesture(.left), defaults: Self.defaults)
        #expect(Self.row(for: Gesture(.left), in: Self.rows(settings))?.state == .removed)
    }

    @Test func systemFunctionRowHasNoSwitchableAction() throws {
        let rows = Self.rows(.default)
        let volumeGesture = try #require(Self.defaults.systemBindings.first { $0.value == .volumeUp }?.key)
        let row = try #require(Self.row(for: volumeGesture, in: rows))
        #expect(row.action == nil)
        #expect(row.isEnabled)
        #expect(row.title == "Lautstärke erhöhen")
    }

    // MARK: Apps

    @Test func appsRowsShowEnabledAndChanges() throws {
        let bases = try Self.bases()
        let firefox = try #require(bases.first { $0.bundleIdentifier == "firefox" })
        let before = try #require(AppsPaneModel.rows(.default, bases: bases).first { $0.identifier == "firefox" })
        #expect(before.isEnabled)
        #expect(!before.canReset)
        #expect(before.entries.first == HelpBarRow(arrows: "↑←", label: "Previous Tab"))

        var settings = GestoSettings.default
        settings.setBundledProfileEnabled(false, base: firefox)
        let after = try #require(AppsPaneModel.rows(settings, bases: bases).first { $0.identifier == "firefox" })
        #expect(!after.isEnabled)
        // Switched off only: it can be reset, but its gestures do not differ (issue #346).
        #expect(after.canReset)
        #expect(!after.isCustomized)
    }

    @Test func appsRowsCoverEveryProfile() throws {
        let bases = try Self.bases()
        let rows = AppsPaneModel.rows(.default, bases: bases)
        #expect(rows.map(\.identifier) == bases.map(\.bundleIdentifier))
    }

    /// "Stop Loading" is a template (off until the user activates it): listed in no row.
    @Test func appsRowsSkipTemplates() throws {
        let row = try #require(AppsPaneModel.rows(.default, bases: Self.bases()).first { $0.identifier == "firefox" })
        #expect(!row.entries.contains { $0.label == "Stop Loading" })
        #expect(row.entries.count == 4)
    }

    // MARK: Entering a gesture

    @Test func gestureEntryAppendsADirection() {
        #expect(GestureEntry.appending(.up, to: Gesture(.left), maximum: 8) == Gesture(.left, .up))
        #expect(GestureEntry.appending(.left, to: Gesture.empty, maximum: 8) == Gesture(.left))
    }

    @Test func gestureEntryRejectsRepeatsAndCaps() {
        #expect(GestureEntry.appending(.left, to: Gesture(.left), maximum: 8) == Gesture(.left))
        #expect(GestureEntry.appending(.down, to: Gesture(.left, .up), maximum: 2) == Gesture(.left, .up))
    }

    @Test func gestureEntryRemovesTheLastDirection() {
        #expect(GestureEntry.removingLast(from: Gesture(.left, .up)) == Gesture(.left))
        #expect(GestureEntry.removingLast(from: Gesture(.left)).isEmpty)
        #expect(GestureEntry.removingLast(from: Gesture.empty).isEmpty)
    }

    // MARK: Search (issue #177)

    @Test func theSearchTextsAreTheSharedGermanTexts() {
        #expect(GesturesPaneModel.searchPlaceholder == "Gesten suchen (z. B. ↓→, rechts, Zurück)")
        #expect(GesturesPaneModel.noResultsText == "Keine passenden Gesten")
    }

    @Test func anEmptyQueryKeepsEveryRow() {
        let all = Self.rows(.default)
        let filtered = GesturesPaneModel.rows(.default, defaults: Self.defaults, matching: GestureSearchQuery(""))
        #expect(filtered == all)
    }

    @Test func aQueryOfArrowsKeepsTheRowsWhoseGestureContainsThem() throws {
        let all = Self.rows(.default)
        let row = try #require(all.first { $0.gesture.directions.count >= 2 })
        let query = GestureSearchQuery(row.arrows)
        let filtered = GesturesPaneModel.rows(.default, defaults: Self.defaults, matching: query)
        #expect(filtered.contains { $0.gesture == row.gesture })
        #expect(filtered.count < all.count)
        for found in filtered {
            #expect(query.matches(gesture: found.gesture, actionTitle: found.title))
        }
    }

    @Test func aQueryWithATitleFindsThatRow() throws {
        let all = Self.rows(.default)
        let row = try #require(all.first { !$0.title.isEmpty })
        let filtered = GesturesPaneModel.rows(.default, defaults: Self.defaults, matching: GestureSearchQuery(row.title))
        #expect(filtered.contains { $0.gesture == row.gesture })
    }

    @Test func aQueryWithoutAMatchKeepsNoRow() {
        let filtered = GesturesPaneModel.rows(.default, defaults: Self.defaults, matching: GestureSearchQuery("xyzxyzxyz"))
        #expect(filtered.isEmpty)
    }
}
