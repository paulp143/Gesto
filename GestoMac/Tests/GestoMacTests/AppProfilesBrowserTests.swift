import Foundation
import GestoCore
import Testing

/// The "Browser" group of the Apps tab (1.7.0): browsers sit in their own group, closed when the
/// settings open, and the group stays open when a switch changes.
@MainActor
@Suite("App profiles browser group")
struct AppProfilesBrowserTests {
    private struct Fixture {
        let settings: SettingsModel
        let model: AppProfilesSettingsModel
    }

    private static let names = [
        "com.apple.finder": "Finder",
        "com.brave.browser": "Brave Browser",
        "com.google.chrome": "Google Chrome",
    ]

    private var finderProfile: ActionProfile {
        ActionProfile(bundleIdentifier: "com.apple.finder", source: "com.apple.finder.json", bindings: ActionBindings())
    }

    private var braveProfile: ActionProfile {
        ActionProfile(bundleIdentifier: "com.brave.Browser", source: "com.brave.Browser.json", bindings: ActionBindings())
    }

    private var chromeProfile: ActionProfile {
        ActionProfile(bundleIdentifier: "com.google.Chrome", source: "com.google.Chrome.json", bindings: ActionBindings())
    }

    private func makeFixture(bundled: [ActionProfile]) -> Fixture {
        let storage = InMemorySettingsStorage(data: nil)
        let settings = SettingsModel(store: SettingsStore(storage: storage))
        let controller = GestureCaptureController()
        controller.attach(FakeGestureCaptureSource())
        let model = AppProfilesSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: controller,
            picker: FakeApplicationPicker(),
            bundledProfiles: bundled,
            appName: { Self.names[$0.lowercased()] }
        )
        return Fixture(settings: settings, model: model)
    }

    @Test("browsers are separated from the other apps and sorted by name")
    func splitAndSorted() {
        let f = makeFixture(bundled: [finderProfile, chromeProfile, braveProfile])
        #expect(f.model.browserProfiles.map(\.id) == ["com.brave.browser", "com.google.chrome"])
        #expect(f.model.otherProfiles.map(\.id) == ["com.apple.finder"])
    }

    @Test("no browser means no group")
    func noBrowserNoGroup() {
        let f = makeFixture(bundled: [finderProfile])
        #expect(f.model.browserProfiles.isEmpty)
        #expect(f.model.otherProfiles.map(\.id) == ["com.apple.finder"])
    }

    @Test("the start selection is an other app, and the group stays closed")
    func startSelectionOutsideGroup() {
        let f = makeFixture(bundled: [braveProfile, finderProfile])
        #expect(f.model.selectedID == "com.apple.finder")
        #expect(f.model.isBrowserGroupExpanded == false)
    }

    @Test("without other apps the first browser is selected and the group is open")
    func startSelectionIsBrowser() {
        let f = makeFixture(bundled: [chromeProfile, braveProfile])
        #expect(f.model.selectedID == "com.brave.browser")
        #expect(f.model.isBrowserGroupExpanded)
    }

    @Test("selecting a browser opens the group")
    func selectionOpensGroup() {
        let f = makeFixture(bundled: [finderProfile, braveProfile])
        #expect(f.model.isBrowserGroupExpanded == false)
        f.model.select("com.brave.browser")
        #expect(f.model.isBrowserGroupExpanded)
    }

    @Test("collapsing the group does not clear a selection inside it")
    func collapseKeepsSelection() {
        let f = makeFixture(bundled: [finderProfile, braveProfile])
        f.model.select("com.brave.browser")
        f.model.setBrowserGroupExpanded(false)
        f.model.listSelectionChanged(nil)
        #expect(f.model.selectedID == "com.brave.browser")
    }

    @Test("a real deselection outside the group is applied")
    func deselectionOutsideGroupApplies() {
        let f = makeFixture(bundled: [finderProfile, braveProfile])
        f.model.listSelectionChanged(nil)
        #expect(f.model.selectedID == nil)
    }

    @Test("switching a browser profile keeps the group open")
    func switchKeepsGroupOpen() {
        let f = makeFixture(bundled: [finderProfile, braveProfile])
        f.model.select("com.brave.browser")
        f.model.setBrowserGroupExpanded(true)
        f.settings.setBundledProfileEnabled(false, base: BundledProfileBase(braveProfile))
        #expect(f.model.isBrowserGroupExpanded)
        #expect(f.model.browserProfiles.map(\.id) == ["com.brave.browser"])
    }
}
