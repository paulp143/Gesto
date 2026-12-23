import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("App choice list")
struct AppChoiceListTests {
    private func program(
        _ desktopID: String, _ name: String, wmClass: String? = nil, executable: String? = nil, shown: Bool = true
    ) -> InstalledProgram {
        InstalledProgram(desktopID: desktopID, name: name, startupWMClass: wmClass, executable: executable, isShown: shown)
    }

    private func choices(
        _ installed: [InstalledProgram], windows: [String] = [], settings: GestoSettings = .default,
        bases: [BundledProfileBase] = []
    ) -> [AppChoice] {
        AppChoiceList.choices(installed: installed, openWindowClasses: windows, settings: settings, bases: bases)
    }

    private let firefoxBase = BundledProfileBase(ActionProfile(
        bundleIdentifier: "firefox", source: "firefox.json", bindings: ActionBindings([Gesture(.up): .builtIn(.copy)])))

    @Test func theClassOfTheEntryIsUsed() {
        let found = choices([program("org.gimp.GIMP.desktop", "GIMP", wmClass: "Gimp")])
        #expect(found.map(\.identifier) == ["Gimp"])
        #expect(found.first?.source == .declared)
    }

    @Test(arguments: [
        ("org.gnome.TextEditor.desktop", "org.gnome.TextEditor"),
        ("org.videolan.VLC.desktop", "org.videolan.VLC"),
        ("firefox_firefox.desktop", "firefox"),
    ])
    func withoutAClassTheEntryIdIsDerived(desktopID: String, identifier: String) {
        let found = choices([program(desktopID, "x")])
        #expect(found.first?.identifier == identifier)
        #expect(found.first?.source == .derived)
    }

    @Test func hiddenAndUnnamedEntriesAreLeftOut() {
        #expect(choices([program("a.desktop", "Hidden", shown: false), program("b.desktop", "  ")]).isEmpty)
    }

    @Test func anIdentifierThatCannotBeStoredIsLeftOut() {
        #expect(choices([program("a.desktop", "A", wmClass: "My App")]).isEmpty)
    }

    @Test func duplicatesBecomeOneAndTheDeclaredClassWins() {
        let found = choices([program("Code.desktop", "Code"), program("vscode.desktop", "Code (2)", wmClass: "code")])
        #expect(found.count == 1)
        #expect(found.first?.source == .declared)
        #expect(found.first?.identifier == "code")
    }

    @Test func theListIsSortedByName() {
        #expect(choices([program("b.desktop", "zeta"), program("a.desktop", "Alpha")]).map(\.name) == ["Alpha", "zeta"])
    }

    @Test func aKnownProfileIsRecognizedByClassEntryOrExecutable() {
        for found in [
            choices([program("x.desktop", "Web", wmClass: "Firefox")], bases: [firefoxBase]),
            choices([program("firefox.desktop", "Web")], bases: [firefoxBase]),
            choices([program("web.desktop", "Web", executable: "/usr/bin/firefox")], bases: [firefoxBase]),
        ] {
            #expect(found.first?.identifier == "firefox")
            #expect(found.first?.hasProfile == true)
        }
    }

    @Test func anOwnProfileCountsButADeletedOneDoesNot() {
        var settings = GestoSettings.default
        settings.createAppProfile(LauncherApp(bundleIdentifier: "org.example.a", name: "A")!, bundled: [])
        #expect(choices([program("org.example.a.desktop", "A")], settings: settings).first?.hasProfile == true)
        settings = .default
        settings.deleteBundledProfile(firefoxBase)
        #expect(choices([program("firefox.desktop", "Web")], settings: settings, bases: [firefoxBase]).first?.hasProfile == false)
    }

    @Test func theSearchMatchesNameOrIdentifierWithoutRegardToCase() {
        let all = choices([program("org.gimp.GIMP.desktop", "Image Editor"), program("b.desktop", "Other")])
        #expect(AppChoiceList.matching("IMAGE", in: all).map(\.name) == ["Image Editor"])
        #expect(AppChoiceList.matching("gimp", in: all).map(\.name) == ["Image Editor"])
        #expect(AppChoiceList.matching("  ", in: all).count == 2)
    }

    // MARK: Open windows (X11)

    @Test func anOpenWindowAndItsProgramAreOneEntryWithTheRealClass() {
        let found = choices([program("org.gnome.Nautilus.desktop", "Files")], windows: ["Org.gnome.Nautilus"])
        #expect(found.count == 1)
        #expect(found.first?.identifier == "Org.gnome.Nautilus")
        #expect(found.first?.source == .window)
        #expect(found.first?.isOpen == true)
        #expect(found.first?.name == "Files")
    }

    @Test func anOpenWindowIsFoundByTheExecutableToo() {
        let found = choices([program("gimp.desktop.desktop", "GIMP", executable: "/usr/bin/gimp-2.10")], windows: ["gimp-2.10"])
        #expect(found.count == 1)
        #expect(found.first?.identifier == "gimp-2.10")
    }

    @Test func severalWindowsOfOneAppAreOneEntry() {
        let found = choices([], windows: ["XTerm", "xterm", "XTerm"])
        #expect(found.map(\.identifier) == ["XTerm"])
        #expect(found.first?.isOpen == true)
        #expect(found.first?.name == "XTerm")
    }

    @Test func openAppsComeFirst() {
        let found = choices([program("a.desktop", "Alpha"), program("z.desktop", "Zeta")], windows: ["z"])
        #expect(found.map(\.name) == ["Zeta", "Alpha"])
    }

    @Test func theSettingsWindowAndAWindowThatCannotBeStoredAreLeftOut() {
        #expect(choices([], windows: ["Gesto-settings", "My App", " "]).isEmpty)
    }

    @Test func anOpenWindowOfAKnownProfileSaysSo() {
        let found = choices([], windows: ["Firefox"], bases: [firefoxBase])
        #expect(found.first?.hasProfile == true)
    }
}
