import GestoCore
import Testing
@testable import GestoLinuxKit

@MainActor
@Suite("LinuxInputPermission")
struct LinuxInputPermissionTests {
    /// Fake hook that counts `start()` calls.
    private final class FakeSource: GestureInputSource {
        var isRunning = false
        var startCount = 0
        func start() throws(GestureInputError) {
            startCount += 1
            isRunning = true
        }
        func stop() { isRunning = false }
    }

    /// Mutable facts and recorded callbacks. Main-actor isolated, so the @Sendable probe may read it.
    @MainActor
    private final class World {
        var facts = LinuxAccessFacts(uinputExists: true, uinputWritable: false, ruleInstalled: false, anyEventNodeReadable: false)
        var advice: [LinuxAccessState] = []
        var observer: (@MainActor () -> Void)?
        var stopCount = 0
        var settingsOpened = 0
    }

    private static func granted() -> LinuxAccessFacts {
        LinuxAccessFacts(uinputExists: true, uinputWritable: true, ruleInstalled: true, anyEventNodeReadable: true)
    }

    private static func permission(_ world: World) -> LinuxInputPermission {
        LinuxInputPermission(
            probe: LinuxInputPermission.Probe(facts: { world.facts }),
            observe: { world.observer = $0 },
            stopObserving: { world.stopCount += 1 },
            showAdvice: { world.advice.append($0) },
            openSettings: { world.settingsOpened += 1 }
        )
    }

    nonisolated static let factCombinations: [LinuxAccessFacts] = (0..<16).map { bits in
        LinuxAccessFacts(uinputExists: bits & 1 != 0, uinputWritable: bits & 2 != 0,
                         ruleInstalled: bits & 4 != 0, anyEventNodeReadable: bits & 8 != 0)
    }

    @Test(arguments: factCombinations)
    func stateMatrix(facts: LinuxAccessFacts) {
        let expected: LinuxAccessState
        if facts.uinputWritable && facts.anyEventNodeReadable {
            expected = .granted
        } else if !facts.uinputExists {
            expected = .uinputMissing
        } else if facts.ruleInstalled {
            expected = .reloginNeeded
        } else {
            expected = .setupNeeded
        }
        #expect(LinuxAccessState(facts) == expected)
    }

    @Test(arguments: [(true, true, true), (true, false, false), (false, true, false), (false, false, false)])
    func grantedRequiresBothRights(uinput: Bool, devices: Bool, expected: Bool) {
        let world = World()
        world.facts = LinuxAccessFacts(uinputExists: true, uinputWritable: uinput, ruleInstalled: false, anyEventNodeReadable: devices)
        #expect(Self.permission(world).isGranted == expected)
    }

    /// The path pkexec runs as root comes from the executable's own location, never from an environment variable.
    @Test func scriptPathComesFromTheExecutableOnly() {
        #expect(
            LinuxAccessSetup.scriptPath(executablePath: "/home/u/.local/opt/gesto/bin/gesto-settings")
                == "/home/u/.local/opt/gesto/bin/../share/gesto/setup-permissions.sh"
        )
    }

    /// The grant on /dev/uinput lets every program of the user's session send keys; the user is told before
    /// the one click that sets it up.
    @Test func setupExplanationWarnsAboutUinputForTheWholeSession() {
        let text = LinuxAccessState.setupNeeded.explanation(executablePath: "/usr/bin/gesto")
        #expect(text.contains("ganze Sitzung"))
        #expect(text.contains("jedes Programm"))
    }

    @Test func explanationNamesSetupScriptForInstallLocation() {
        let debSetup = LinuxAccessState.setupNeeded.explanation(executablePath: "/usr/bin/gesto")
        #expect(debSetup.contains("sudo /usr/share/gesto/setup-permissions.sh"))

        let debUinput = LinuxAccessState.uinputMissing.explanation(executablePath: "/usr/bin/gesto")
        #expect(debUinput.contains("sudo /usr/share/gesto/setup-permissions.sh"))

        let localSetup = LinuxAccessState.setupNeeded.explanation(
            executablePath: "/home/u/.local/opt/gesto/bin/gesto"
        )
        #expect(localSetup.contains("sudo /home/u/.local/opt/gesto/share/gesto/setup-permissions.sh"))
    }

    @Test func terminalCommandQuotesPathsWithSpacesAndRejectsControlCharacters() {
        #expect(
            LinuxAccessSetup.terminalCommand(executablePath: "/opt/my app/bin/gesto")
                == "sudo '/opt/my app/share/gesto/setup-permissions.sh'"
        )
        #expect(
            LinuxAccessSetup.terminalCommand(executablePath: "/opt/it's/bin/gesto")
                == "sudo '/opt/it'\\''s/share/gesto/setup-permissions.sh'"
        )
        #expect(
            LinuxAccessSetup.terminalCommand(executablePath: "/bad\npath/bin/gesto")
                == "sudo /usr/share/gesto/setup-permissions.sh"
        )
        #expect(
            LinuxAccessSetup.terminalCommand(executablePath: "relative/gesto")
                == "sudo /usr/share/gesto/setup-permissions.sh"
        )
    }

    private static let rootDirectory = LinuxAccessSetup.PathStatus(ownerID: 0, mode: 0o040755, isSymbolicLink: false)
    private static let rootScript = LinuxAccessSetup.PathStatus(ownerID: 0, mode: 0o100755, isSymbolicLink: false)

    /// The .deb layout: root owns the script and every directory above it.
    @Test func rootOwnedScriptIsSafeToRunAsRoot() {
        var asked: [String] = []
        let safe = LinuxAccessSetup.isSafeToRunAsRoot(path: "/usr/share/gesto/setup-permissions.sh") { path in
            asked.append(path)
            return path.hasSuffix(".sh") ? Self.rootScript : Self.rootDirectory
        }
        #expect(safe)
        #expect(asked == ["/", "/usr", "/usr/share", "/usr/share/gesto", "/usr/share/gesto/setup-permissions.sh"])
    }

    /// A local install under the home folder: the user owns the directories and could swap the script.
    @Test func userOwnedDirectoryIsNotSafeToRunAsRoot() {
        let safe = LinuxAccessSetup.isSafeToRunAsRoot(path: "/home/u/.local/opt/gesto/share/gesto/setup-permissions.sh") { path in
            path == "/" || path == "/home" ? Self.rootDirectory
                : LinuxAccessSetup.PathStatus(ownerID: 1000, mode: 0o040755, isSymbolicLink: false)
        }
        #expect(!safe)
    }

    @Test(arguments: [
        LinuxAccessSetup.PathStatus(ownerID: 0, mode: 0o100775, isSymbolicLink: false),  // group-writable
        LinuxAccessSetup.PathStatus(ownerID: 0, mode: 0o100757, isSymbolicLink: false),  // world-writable
        LinuxAccessSetup.PathStatus(ownerID: 0, mode: 0o120777, isSymbolicLink: true),   // symbolic link
        LinuxAccessSetup.PathStatus(ownerID: 1000, mode: 0o100755, isSymbolicLink: false),  // owned by the user
    ])
    func unsafeScriptIsRejected(script: LinuxAccessSetup.PathStatus) {
        let safe = LinuxAccessSetup.isSafeToRunAsRoot(path: "/usr/share/gesto/setup-permissions.sh") { path in
            path.hasSuffix(".sh") ? script : Self.rootDirectory
        }
        #expect(!safe)
    }

    @Test func writableParentDirectoryIsRejected() {
        let safe = LinuxAccessSetup.isSafeToRunAsRoot(path: "/usr/share/gesto/setup-permissions.sh") { path in
            if path == "/usr/share/gesto" { return LinuxAccessSetup.PathStatus(ownerID: 0, mode: 0o041777, isSymbolicLink: false) }
            return path.hasSuffix(".sh") ? Self.rootScript : Self.rootDirectory
        }
        #expect(!safe)
    }

    @Test(arguments: ["", "usr/share/gesto/setup-permissions.sh", "/", "/usr/share/../gesto/x.sh", "/usr/./share/x.sh", "/usr//share/x.sh", "/usr/share/"])
    func nonCanonicalPathIsRejected(path: String) {
        #expect(!LinuxAccessSetup.isSafeToRunAsRoot(path: path) { _ in Self.rootScript })
    }

    @Test func unreadablePathIsRejected() {
        #expect(!LinuxAccessSetup.isSafeToRunAsRoot(path: "/usr/share/gesto/setup-permissions.sh") { path in
            path == "/usr/share" ? nil : Self.rootDirectory
        })
    }

    @Test func scriptPathRequiresSafeAbsoluteExecutablePath() {
        #expect(
            LinuxAccessSetup.scriptPath(executablePath: "/usr/bin/gesto-settings")
                == "/usr/bin/../share/gesto/setup-permissions.sh"
        )
        #expect(LinuxAccessSetup.scriptPath(executablePath: "gesto-settings") == nil)
        #expect(LinuxAccessSetup.scriptPath(executablePath: "./gesto-settings") == nil)
        #expect(LinuxAccessSetup.scriptPath(executablePath: "-bad/gesto-settings") == nil)
        #expect(LinuxAccessSetup.scriptPath(executablePath: "/bad\npath/gesto-settings") == nil)
        #expect(LinuxAccessSetup.scriptPath(executablePath: "/bad\u{202E}bidi/gesto-settings") == nil)
    }

    @Test(arguments: [LinuxAccessState.granted, .setupNeeded, .uinputMissing, .reloginNeeded])
    func explanationNeverMentionsInputGroup(state: LinuxAccessState) {
        let text = state.explanation(executablePath: "/usr/bin/gesto")
        #expect(!text.contains("input\""))
        #expect(!text.lowercased().contains("gruppe"))
        #expect(!text.isEmpty)
    }

    @Test func requestGrantShowsAdviceAndRecordsIt() {
        let world = World()
        let permission = Self.permission(world)
        #expect(!permission.hasRequestedGrant)
        permission.requestGrant()
        #expect(permission.hasRequestedGrant)
        #expect(world.advice == [.setupNeeded])
    }

    @Test func openSettingsCallsClosure() {
        let world = World()
        Self.permission(world).openSettings()
        #expect(world.settingsOpened == 1)
    }

    @Test func observeForwardsChanges() {
        let world = World()
        let permission = Self.permission(world)
        var calls = 0
        permission.startObserving { calls += 1 }
        world.observer?()
        #expect(calls == 1)
        permission.stopObserving()
        #expect(world.stopCount == 1)
    }

    @Test func controllerRunsWhenGranted() {
        let world = World()
        world.facts = Self.granted()
        let source = FakeSource()
        let controller = GestureInputController(source: source, permission: Self.permission(world))
        controller.activate()
        #expect(controller.status == .running)
        #expect(source.startCount == 1)
    }

    @Test func controllerReportsPermissionMissingAndNeverStartsTheSource() {
        let world = World()
        let source = FakeSource()
        let controller = GestureInputController(source: source, permission: Self.permission(world))
        controller.activate()
        #expect(controller.status == .permissionMissing)
        #expect(source.startCount == 0)
        #expect(world.advice == [.setupNeeded])
    }

    @Test func controllerStartsAfterObservedGrant() {
        let world = World()
        let source = FakeSource()
        let controller = GestureInputController(source: source, permission: Self.permission(world))
        controller.activate()
        #expect(controller.status == .permissionMissing)
        world.facts = Self.granted()
        world.observer?()
        #expect(controller.status == .running)
        #expect(source.startCount == 1)
    }
}
