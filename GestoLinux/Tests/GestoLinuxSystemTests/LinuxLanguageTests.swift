import Foundation
import GestoCore
import Testing

@testable import GestoLinuxSystem
import GestoLinuxKit

@Suite("Linux language (issue #265)")
struct LinuxLanguageTests {
    private func data(_ json: String) -> Data { Data(json.utf8) }

    @Test("System language follows the environment")
    func systemFollowsEnvironment() {
        #expect(LinuxLanguage.resolve(environment: ["LANG": "de_DE.UTF-8"], settingsData: nil) == .german)
        #expect(LinuxLanguage.resolve(environment: ["LANG": "C"], settingsData: nil) == .english)
        #expect(LinuxLanguage.resolve(environment: ["LANGUAGE": "en", "LANG": "de_DE.UTF-8"], settingsData: nil) == .english)
        #expect(LinuxLanguage.resolve(environment: [:], settingsData: nil) == .english)
    }

    @Test("The stored preference wins over the environment")
    func storedPreferenceWins() {
        #expect(LinuxLanguage.resolve(environment: ["LANG": "de_DE.UTF-8"], settingsData: data(#"{"language":"en"}"#)) == .english)
        #expect(LinuxLanguage.resolve(environment: ["LANG": "en_US.UTF-8"], settingsData: data(#"{"language":"de"}"#)) == .german)
        #expect(LinuxLanguage.resolve(environment: ["LANG": "de_DE.UTF-8"], settingsData: data(#"{"language":"system"}"#)) == .german)
    }

    @Test("Unreadable settings fall back to the system language")
    func brokenSettings() {
        #expect(LinuxLanguage.resolve(environment: ["LANG": "de_DE.UTF-8"], settingsData: data("not json")) == .german)
    }

    @Test("The settings file is settings.json in the config directory")
    func settingsFile() {
        let environment = ["XDG_CONFIG_HOME": "/tmp/x"]
        #expect(LinuxLanguage.settingsFile(environment: environment) == "/tmp/x/gesto/settings.json")
        #expect(LinuxLanguage.settingsFile(environment: environment) == LinuxPaths.configDirectory(environment: environment)! + "/settings.json")
        #expect(LinuxLanguage.settingsFile(environment: [:]) == nil)
    }
}
