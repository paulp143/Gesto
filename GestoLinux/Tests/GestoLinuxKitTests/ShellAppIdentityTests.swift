import Foundation
import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

/// Which of the identifiers a Wayland window reports names its app.
@Suite("Shell app identity")
struct ShellAppIdentityTests {
    private func window(_ wmClass: String, _ instance: String = "", _ sandbox: String = "", _ gtk: String = "") -> ShellWindow {
        ShellWindow(id: 1, isNormal: true, wmClass: wmClass, instance: instance, sandboxAppID: sandbox, gtkAppID: gtk)
    }

    @Test func theFirstIdentifierWithAProfileWinsInTheOrderClassInstanceSandboxGtk() {
        let all = window("a", "b", "c", "d")
        #expect(ShellAppIdentity.identifier(all) { _ in true } == "a")
        #expect(ShellAppIdentity.identifier(all) { $0 != "a" } == "b")
        #expect(ShellAppIdentity.identifier(all) { $0 == "c" || $0 == "d" } == "c")
        #expect(ShellAppIdentity.identifier(all) { $0 == "d" } == "d")
    }

    @Test func withoutAProfileTheFirstNonEmptyIdentifierNamesTheApp() {
        #expect(ShellAppIdentity.identifier(window("a", "b")) { _ in false } == "a")
        #expect(ShellAppIdentity.identifier(window("", "", "c", "d")) { _ in false } == "c")
        #expect(ShellAppIdentity.identifier(window("")) { _ in true } == nil)
    }

    @Test func emptyIdentifiersAreNeverAsked() {
        var asked: [String] = []
        _ = ShellAppIdentity.identifier(window("", "b")) { asked.append($0); return false }
        #expect(asked == ["b"])
    }

    /// The identifiers measured in a GNOME Shell 46 (tasks Phase 20, S3): each app finds its bundled profile.
    @Test(arguments: [
        ("brave-browser", "brave-browser"),
        ("Brave-browser", "brave-browser"),
        ("com.microsoft.VSCode", "com.microsoft.VSCode"),
        ("org.gnome.Nautilus", "org.gnome.nautilus"),
    ])
    func theMeasuredIdentifiersFindTheBundledProfiles(wmClass: String, profile: String) throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/profiles")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".json") }
        let files = names.sorted().map { ProfileFile(name: $0, data: try? Data(contentsOf: folder.appendingPathComponent($0))) }
        let catalog = ProfileCatalog.load(files, global: LinuxActionMap.defaults).catalog
        let identifier = ShellAppIdentity.identifier(window(wmClass)) { catalog.profile(forBundleIdentifier: $0) != nil }
        #expect(catalog.profile(forBundleIdentifier: identifier)?.bundleIdentifier == profile)
    }
}
