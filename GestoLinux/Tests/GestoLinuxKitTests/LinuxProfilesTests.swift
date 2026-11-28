import Foundation
import GestoCore
import Testing
@testable import GestoLinuxKit

/// The bundled Linux app profiles (issue #170) in `GestoLinux/Resources/profiles`.
@Suite("Linux profiles")
struct LinuxProfilesTests {
    static let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Resources/profiles")

    static func files() throws -> [ProfileFile] {
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".json") }
            .sorted()
        return names.map { ProfileFile(name: $0, data: FileManager.default.contents(atPath: directory.appendingPathComponent($0).path)) }
    }

    static func profiles() throws -> [ActionProfile] {
        try ProfileCatalog.load(files(), global: LinuxActionMap.defaults).catalog.profiles
    }

    /// Every shortcut of a profile, active bindings and templates.
    static func shortcuts(_ profile: ActionProfile) -> [CustomAction] {
        (Array(profile.bindings.actions.values) + Array(profile.templates.actions.values)).compactMap { action in
            if case .custom(let custom) = action { custom } else { nil }
        }
    }

    @Test func allProfilesLoadWithoutErrors() throws {
        let result = ProfileCatalog.load(try Self.files(), global: LinuxActionMap.defaults)
        #expect(result.errors.isEmpty, "\(result.errors)")
        #expect(result.catalog.profiles.count == 5)
    }

    @Test func identifierIsFileStem() throws {
        for profile in try Self.profiles() {
            #expect(profile.source == profile.bundleIdentifier + ".json")
        }
    }

    @Test func noProfileUsesCommand() throws {
        for profile in try Self.profiles() {
            for shortcut in Self.shortcuts(profile) {
                #expect(!shortcut.keys.modifiers.contains(.command), "\(profile.source): \(shortcut.title)")
            }
        }
    }

    @Test(arguments: LinuxKeyboardLayout.allCases)
    func everyBindingConvertsOnEveryLayout(layout: LinuxKeyboardLayout) throws {
        for profile in try Self.profiles() {
            let shortcuts = Self.shortcuts(profile)
            #expect(!shortcuts.isEmpty)
            for shortcut in shortcuts {
                #expect(LinuxKeyStroke(shortcut.keys, layout: layout) != nil, "\(profile.source): \(shortcut.title)")
            }
        }
    }

    @Test func requiredAppsPresent() throws {
        let identifiers = Set(try Self.profiles().map(\.bundleIdentifier))
        #expect(identifiers.isSuperset(of: ["firefox", "chromium", "code", "org.gnome.nautilus"]))
    }

    @Test func chromiumVariantsAreIdentical() throws {
        let profiles = try Self.profiles()
        let chromium = try #require(profiles.first { $0.bundleIdentifier == "chromium" })
        let deb = try #require(profiles.first { $0.bundleIdentifier == "chromium-browser" })
        #expect(chromium.bindings == deb.bindings)
        #expect(chromium.templates == deb.templates)
    }
}
