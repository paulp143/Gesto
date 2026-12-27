import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Apps pane model")
struct AppsPaneModelTests {
    private static let bases: [BundledProfileBase] =
        (try? LinuxProfilesTests.files()).map {
            ProfileCatalog.load($0, global: LinuxActionMap.defaults).catalog.profiles.map { BundledProfileBase($0) }
        } ?? []

    private let editor = LauncherApp(bundleIdentifier: "org.example.editor", name: "Editor")!

    private func firefox() throws -> BundledProfileBase {
        try #require(Self.bases.first { $0.bundleIdentifier == "firefox" })
    }

    private func row(_ identifier: String, _ settings: GestoSettings) -> AppProfileRow? {
        AppsPaneModel.rows(settings, bases: Self.bases).first { $0.identifier == identifier }
    }

    @Test func theBundledProfilesComeFirstThenTheOwnOnes() throws {
        var settings = GestoSettings.default
        settings.createAppProfile(editor, bundled: Self.bases)
        let rows = AppsPaneModel.rows(settings, bases: Self.bases)
        #expect(rows.map(\.identifier) == Self.bases.map(\.bundleIdentifier) + ["org.example.editor"])
        #expect(rows.last?.isOwn == true)
        #expect(rows.last?.name == "Editor")
    }

    @Test func bundledProfilesAreNamed() throws {
        #expect(row("firefox", .default)?.name == "Firefox")
        #expect(row("com.microsoft.VSCode", .default)?.name == "Visual Studio Code")
    }

    @Test func theCaptionSaysHowAProfileDiffers() throws {
        let firefox = try firefox()
        var settings = GestoSettings.default
        #expect(row("firefox", settings)?.caption == "")
        #expect(row("firefox", settings)?.canReset == false)
        settings.setBundledProfileEnabled(false, base: firefox)
        #expect(row("firefox", settings)?.caption == "Aus")
        #expect(row("firefox", settings)?.isCustomized == false)
        #expect(row("firefox", settings)?.canReset == true)
        settings.setBundledProfileBinding(.builtIn(.copy), for: Gesture(.up, .up), base: firefox)
        #expect(row("firefox", settings)?.caption == "Aus, angepasst")
        settings.setBundledProfileEnabled(true, base: firefox)
        #expect(row("firefox", settings)?.caption == "Angepasst")
        #expect(row("firefox", settings)?.isCustomized == true)
    }

    @Test func resettingRemovesTheChanges() throws {
        let firefox = try firefox()
        var settings = GestoSettings.default
        settings.setBundledProfileBinding(.builtIn(.copy), for: Gesture(.up, .up), base: firefox)
        AppsPaneModel.reset("firefox", bases: Self.bases, in: &settings)
        #expect(row("firefox", settings)?.caption == "")
    }

    @Test func aDeletedBundledProfileIsGoneAndItsAppUsesTheGlobalGestures() throws {
        let firefox = try firefox()
        var settings = GestoSettings.default
        AppsPaneModel.delete("firefox", bases: Self.bases, in: &settings)
        #expect(row("firefox", settings) == nil)
        let catalog = settings.profileCatalog(
            global: settings.globalBindings(defaults: LinuxActionMap.defaults), bundled: [firefox], browserTemplate: .linux)
        #expect(catalog.profile(forBundleIdentifier: "firefox") == nil)
    }

    @Test func deletingAnOwnProfileRemovesItAndItsUnusedShortcut() throws {
        var settings = GestoSettings.default
        settings.createAppProfile(editor, bundled: Self.bases)
        settings.addUserShortcut(title: "K", keys: KeyCombination(key: "k", modifiers: .control)!, id: "k")
        settings.setAppProfileBinding(.userShortcut(id: "k"), for: Gesture(.up), bundleIdentifier: editor.bundleIdentifier)
        AppsPaneModel.delete(editor.bundleIdentifier, bases: Self.bases, in: &settings)
        #expect(settings.appProfiles.isEmpty)
        #expect(settings.userShortcuts.isEmpty)
    }

    @Test func theScopeOfAProfileFollowsItsKind() throws {
        var settings = GestoSettings.default
        settings.createAppProfile(editor, bundled: Self.bases)
        let bases = Self.bases
        let firefox = try firefox()
        #expect(AppsPaneModel.scope(for: "firefox", settings: settings, bases: bases) == .bundledProfile(firefox))
        #expect(AppsPaneModel.scope(for: editor.bundleIdentifier, settings: settings, bases: bases)
            == .ownProfile(bundleIdentifier: editor.bundleIdentifier))
        #expect(AppsPaneModel.scope(for: "nothing", settings: settings, bases: bases) == nil)
        AppsPaneModel.delete("firefox", bases: bases, in: &settings)
        #expect(AppsPaneModel.scope(for: "firefox", settings: settings, bases: bases) == nil)
    }

    @Test func aProfileWithASpaceInItsIdentifierCannotBeChanged() {
        let spaced = BundledProfileBase(ActionProfile(
            bundleIdentifier: "my app", source: "a.json", bindings: ActionBindings()))
        let row = AppsPaneModel.rows(.default, bases: [spaced]).first
        #expect(row?.isStorable == false)
        let unstorable = AppsPaneModel.rows(.default, bases: Self.bases).filter { !$0.isStorable }
        #expect(unstorable.isEmpty)
    }

    /// Browsers of the shipped Linux profiles (1.7.0), which the "Browser" group lists.
    private static let browserIdentifiers: Set<String> = ["brave-browser", "chromium-browser", "chromium", "firefox", "google-chrome"]

    @Test func browsersAreMarkedFromTheShippedProfiles() throws {
        let rows = AppsPaneModel.rows(GestoSettings.default, bases: Self.bases)
        #expect(Set(rows.filter(\.isBrowser).map(\.identifier)) == Self.browserIdentifiers)
        #expect(try #require(row("code", GestoSettings.default)).isBrowser == false)
    }

    @Test func groupsSplitBrowsersAndKeepTheFlatOrder() {
        let rows = AppsPaneModel.rows(GestoSettings.default, bases: Self.bases)
        let groups = AppsPaneModel.groups(rows)
        #expect(groups.browsers.map(\.identifier) == rows.map(\.identifier).filter { Self.browserIdentifiers.contains($0) })
        #expect(groups.others.map(\.identifier) == rows.map(\.identifier).filter { !Self.browserIdentifiers.contains($0) })
        #expect(groups.browsers.count + groups.others.count == rows.count)
    }

    @Test func noBrowserMeansAnEmptyGroup() {
        let rows = AppsPaneModel.rows(GestoSettings.default, bases: Self.bases).filter { !$0.isBrowser }
        let groups = AppsPaneModel.groups(rows)
        #expect(groups.browsers.isEmpty)
        #expect(groups.others.count == rows.count)
    }

    // MARK: - "Als Browser behandeln" on Linux (1.7.0)

    private let ownIdentifier = "org.example.editor"

    @Test func markingAnOwnProfileKeepsItsRowAndAddsTheTemplate() throws {
        var settings = GestoSettings.default
        settings.createAppProfile(editor, bundled: Self.bases)
        #expect(AppsPaneModel.setIsBrowser(true, ownIdentifier, in: &settings))
        let marked = try #require(row(ownIdentifier, settings))
        #expect(marked.isOwn)
        #expect(marked.isBrowser)
        #expect(marked.canReset == false)
        #expect(marked.isCustomized == false)
        #expect(marked.entries.contains { $0.label == "Previous Tab" })
    }

    @Test func markingChangesTheScopeToTheBrowserTemplate() throws {
        var settings = GestoSettings.default
        settings.createAppProfile(editor, bundled: Self.bases)
        #expect(AppsPaneModel.scope(for: ownIdentifier, settings: settings, bases: Self.bases) == .ownProfile(bundleIdentifier: ownIdentifier))
        _ = AppsPaneModel.setIsBrowser(true, ownIdentifier, in: &settings)
        guard case .bundledProfile(let base)? = AppsPaneModel.scope(for: ownIdentifier, settings: settings, bases: Self.bases) else {
            Issue.record("a marked profile has no browser scope")
            return
        }
        #expect(base.isOwnProfile)
        #expect(base.bundleIdentifier == ownIdentifier)
    }

    @Test func unmarkingReturnsTheOwnScope() throws {
        var settings = GestoSettings.default
        settings.createAppProfile(editor, bundled: Self.bases)
        _ = AppsPaneModel.setIsBrowser(true, ownIdentifier, in: &settings)
        #expect(AppsPaneModel.setIsBrowser(false, ownIdentifier, in: &settings))
        #expect(try #require(row(ownIdentifier, settings)).isBrowser == false)
        #expect(AppsPaneModel.scope(for: ownIdentifier, settings: settings, bases: Self.bases) == .ownProfile(bundleIdentifier: ownIdentifier))
    }

    @Test func deletingAMarkedProfileRemovesIt() {
        var settings = GestoSettings.default
        settings.createAppProfile(editor, bundled: Self.bases)
        _ = AppsPaneModel.setIsBrowser(true, ownIdentifier, in: &settings)
        AppsPaneModel.delete(ownIdentifier, bases: Self.bases, in: &settings)
        #expect(row(ownIdentifier, settings) == nil)
    }

    @Test func markingAnUnknownProfileIsRefused() {
        var settings = GestoSettings.default
        #expect(AppsPaneModel.setIsBrowser(true, "org.example.none", in: &settings) == false)
    }
}
