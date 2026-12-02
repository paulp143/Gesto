import Darwin
import Foundation
import GestoCore
import os
import Testing

/// The installer (issue #195) on temporary folders that stand in for /Applications: a real atomic swap, a fake
/// relaunch helper. Nothing here touches an installed app.
@Suite("App bundle installer")
struct AppBundleInstallerTests {
    private let version = ReleaseVersion(major: 1, minor: 2, patch: 3)!

    private func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("gesto-installer-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// The requirement the fixtures satisfy; the installer checks it again right before the swap.
    private let requirement = #"identifier "com.gesto.test""#

    /// An app at `url` (`<name>.app`) with a marker file, so a test can tell which app it holds. It is signed ad hoc
    /// after the marker is written, because the installer checks the signature before it swaps.
    @discardableResult
    private func makeApp(at url: URL, marker: String, version: String = "1.2.3") throws -> URL {
        let name = url.deletingPathExtension().lastPathComponent
        let app = try SignedAppFixture.makeApp(in: url.deletingLastPathComponent(), name: name, version: version, signed: false)
        let resources = app.appendingPathComponent("Contents/Resources")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        try marker.write(to: resources.appendingPathComponent("marker.txt"), atomically: true, encoding: .utf8)
        try SignedAppFixture.run("/usr/bin/codesign", ["--force", "--sign", "-", "--options", "runtime", app.path])
        return app
    }

    private func marker(of app: URL) -> String? {
        try? String(contentsOf: app.appendingPathComponent("Contents/Resources/marker.txt"), encoding: .utf8)
    }

    /// Records what the installer asked the relaunch helper to do. Each launch makes a pipe and hands only its
    /// write end to the installer, like the real helper: `lifelineIsOpen` is true exactly as long as the installer
    /// holds that end.
    private final class FakeHelper: Sendable {
        private struct State {
            var launched: [RelaunchHelper.Arguments] = []
            var readEnd: FileHandle?
        }

        private let state = OSAllocatedUnfairLock(initialState: State())
        private let fails: Bool

        init(fails: Bool = false) {
            self.fails = fails
        }

        var calls: [RelaunchHelper.Arguments] { state.withLock { $0.launched } }

        func launch(_ arguments: RelaunchHelper.Arguments) throws -> FileHandle {
            state.withLock { $0.launched.append(arguments) }
            if fails { throw CocoaError(.fileWriteUnknown) }
            let pipe = Pipe()
            // Non-blocking, so "still open" and "closed" can be told apart without waiting.
            _ = fcntl(pipe.fileHandleForReading.fileDescriptor, F_SETFL, O_NONBLOCK)
            state.withLock { $0.readEnd = pipe.fileHandleForReading }
            return pipe.fileHandleForWriting
        }

        /// True while a write end is open; false once all are closed (end of file).
        var lifelineIsOpen: Bool {
            guard let readEnd = state.withLock({ $0.readEnd }) else { return false }
            var byte: UInt8 = 0
            let count = read(readEnd.fileDescriptor, &byte, 1)
            return count == -1 && errno == EAGAIN
        }
    }

    // MARK: blocker

    @Test("the blocker is picked by priority: signature, translocation, volume, then write access")
    func blockerTable() {
        let normal = "/Applications/Gesto.app"
        let translocated = "/private/var/folders/x/AppTranslocation/U/d/Gesto.app"
        let table: [(path: String, signed: Bool, readOnly: Bool, writable: Bool, expected: UpdateInstallBlocker?)] = [
            (normal, true, false, true, nil),
            (normal, false, false, true, .notReleaseSigned),
            (translocated, true, false, true, .translocated),
            (normal, true, true, true, .readOnlyVolume),
            (normal, true, false, false, .folderNotWritable),
            // The first reason in the order wins.
            (translocated, false, true, false, .notReleaseSigned),
            (translocated, true, true, false, .translocated),
            (normal, true, true, false, .readOnlyVolume),
        ]
        for row in table {
            #expect(
                AppBundleInstaller.blocker(
                    bundlePath: row.path, isReleaseSigned: row.signed, isOnReadOnlyVolume: row.readOnly, isFolderWritable: row.writable
                ) == row.expected,
                "\(row.path) signed \(row.signed) readOnly \(row.readOnly) writable \(row.writable)"
            )
        }
    }

    private func makeInstaller(bundle: URL, requirement: String?? = .none, helper: FakeHelper = FakeHelper()) -> AppBundleInstaller {
        let text = requirement ?? self.requirement
        return AppBundleInstaller(
            bundleURL: bundle, processIdentifier: 4242, requirementText: { text },
            openTool: URL(fileURLWithPath: "/usr/bin/open"), launchHelper: { try helper.launch($0) }
        )
    }

    @Test("an app that is not release-signed cannot replace itself")
    func notReleaseSigned() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let bundle = try makeApp(at: folder.appendingPathComponent("Gesto.app"), marker: "A")
        #expect(makeInstaller(bundle: bundle, requirement: .some(nil)).blocker() == .notReleaseSigned)
    }

    @Test("a signed app in a folder the user can write to can replace itself")
    func writableFolder() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let bundle = try makeApp(at: folder.appendingPathComponent("Gesto.app"), marker: "A")
        #expect(makeInstaller(bundle: bundle).blocker() == nil)
    }

    @Test("a folder or an app that the user cannot write to blocks")
    func notWritable() throws {
        let folder = try makeFolder()
        let bundle = try makeApp(at: folder.appendingPathComponent("Gesto.app"), marker: "A")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bundle.path)
            try? FileManager.default.removeItem(at: folder)
        }
        let installer = makeInstaller(bundle: bundle)

        // Renaming a directory needs write access to its parent folder...
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        #expect(installer.blocker() == .folderNotWritable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        #expect(installer.blocker() == nil)

        // ...and to the app itself.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: bundle.path)
        #expect(installer.blocker() == .folderNotWritable)
    }

    @Test("an app running from a read-only disk image blocks")
    func readOnlyDiskImage() throws {
        let folder = try makeFolder()
        let mountPoint = folder.appendingPathComponent("mnt")
        defer {
            // `-force` so that a failed test does not leave the image mounted.
            try? SignedAppFixture.run("/usr/bin/hdiutil", ["detach", mountPoint.path, "-force"])
            try? FileManager.default.removeItem(at: folder)
        }
        // A small read-only image with an app in it, attached below the test folder (not under /Volumes), like
        // the disk image a user opens the app from.
        let source = folder.appendingPathComponent("source")
        try makeApp(at: source.appendingPathComponent("Gesto.app"), marker: "A")
        let image = folder.appendingPathComponent("test.dmg")
        try SignedAppFixture.run("/usr/bin/hdiutil", [
            "create", "-srcfolder", source.path, "-format", "UDRO", "-volname", "GestoInstallerTest", "-ov", image.path,
        ])
        try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        try SignedAppFixture.run("/usr/bin/hdiutil", [
            "attach", image.path, "-readonly", "-nobrowse", "-noverify", "-noautoopen", "-mountpoint", mountPoint.path,
        ])
        let bundle = mountPoint.appendingPathComponent("Gesto.app")
        #expect(FileManager.default.fileExists(atPath: bundle.path))
        #expect(makeInstaller(bundle: bundle).blocker() == .readOnlyVolume)
    }

    @Test("an app in the sealed system volume blocks, whichever reason macOS gives")
    func systemVolume() {
        // macOS does not report the sealed system volume as read-only, but nobody can write there: the user-facing
        // result is the same. Only attributes are read; nothing is written.
        let installer = AppBundleInstaller(
            bundleURL: URL(fileURLWithPath: "/System/Applications/Calculator.app"), processIdentifier: 1,
            requirementText: { "anchor apple" }, launchHelper: { _ in FileHandle.nullDevice }
        )
        let blocker = installer.blocker()
        #expect(blocker == .readOnlyVolume || blocker == .folderNotWritable)
    }

    // MARK: work directory and discard

    @Test("the work directory is a new folder on the volume of the app")
    func workDirectory() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let bundle = try makeApp(at: folder.appendingPathComponent("Gesto.app"), marker: "A")
        let installer = makeInstaller(bundle: bundle)
        let first = try installer.makeWorkDirectory()
        let second = try installer.makeWorkDirectory()
        defer { installer.discard(workDirectory: first); installer.discard(workDirectory: second) }
        #expect(first != second)
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: first.path, isDirectory: &isDirectory) && isDirectory.boolValue)
        let appVolume = try bundle.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier
        let workVolume = try first.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier
        #expect(appVolume?.isEqual(workVolume) == true, "the swap needs both on one volume")
    }

    @Test("discard removes the directory and can be called again")
    func discardIsIdempotent() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let bundle = try makeApp(at: folder.appendingPathComponent("Gesto.app"), marker: "A")
        let installer = makeInstaller(bundle: bundle)
        let work = try installer.makeWorkDirectory()
        try Data("x".utf8).write(to: work.appendingPathComponent("file"))
        installer.discard(workDirectory: work)
        #expect(!FileManager.default.fileExists(atPath: work.path))
        installer.discard(workDirectory: work)
        installer.discard(workDirectory: folder.appendingPathComponent("never existed"))
    }

    // MARK: swap

    @Test("swap exchanges two folders in one step")
    func swapExchanges() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = try makeApp(at: folder.appendingPathComponent("A.app"), marker: "A")
        let b = try makeApp(at: folder.appendingPathComponent("B.app"), marker: "B")
        try AppBundleInstaller.swap(a, b)
        #expect(marker(of: a) == "B")
        #expect(marker(of: b) == "A")
    }

    @Test("swap with a folder that does not exist fails and changes nothing")
    func swapFails() throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = try makeApp(at: folder.appendingPathComponent("A.app"), marker: "A")
        #expect(throws: UpdateInstallFailure.installFailed) {
            try AppBundleInstaller.swap(a, folder.appendingPathComponent("missing.app"))
        }
        #expect(marker(of: a) == "A")
    }

    // MARK: install

    /// An installed app "A", and a verified update "B" in a work directory made by the installer.
    private func prepare(in folder: URL, helper: FakeHelper) throws -> (installer: AppBundleInstaller, bundle: URL, work: URL, update: VerifiedUpdate) {
        let bundle = try makeApp(at: folder.appendingPathComponent("Gesto.app"), marker: "A")
        let installer = makeInstaller(bundle: bundle, helper: helper)
        let work = try installer.makeWorkDirectory()
        let newApp = try makeApp(at: work.appendingPathComponent("extracted").appendingPathComponent("Gesto.app"), marker: "B")
        return (installer, bundle, work, VerifiedUpdate(appURL: newApp, version: version))
    }

    @Test("install puts the new app in place, keeps the old one in the work directory and starts the helper")
    func installSwapsAndStartsTheHelper() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = FakeHelper()
        let (installer, bundle, work, update) = try prepare(in: folder, helper: helper)
        defer { installer.discard(workDirectory: work) }

        try await installer.install(update, workDirectory: work)

        #expect(marker(of: bundle) == "B", "the new app is at the old location")
        #expect(marker(of: update.appURL) == "A", "the old app is in the work directory")
        let calls = helper.calls
        #expect(calls.count == 1)
        #expect(calls.first?.processIdentifier == 4242)
        #expect(calls.first?.appURL.standardizedFileURL.path == bundle.resolvingSymlinksInPath().standardizedFileURL.path)
        #expect(calls.first?.workDirectory == work)
        #expect(calls.first?.openTool.path == "/usr/bin/open")
    }

    @Test("the installer keeps the helper's pipe open until it is gone itself")
    func lifelineStaysOpen() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = FakeHelper()
        let bundle = try makeApp(at: folder.appendingPathComponent("Gesto.app"), marker: "A")
        var installer: AppBundleInstaller? = makeInstaller(bundle: bundle, helper: helper)
        let work = try #require(installer).makeWorkDirectory()
        defer { try? FileManager.default.removeItem(at: work) }
        let newApp = try makeApp(at: work.appendingPathComponent("extracted").appendingPathComponent("Gesto.app"), marker: "B")
        #expect(!helper.lifelineIsOpen, "nothing is open before the install")

        try await #require(installer).install(VerifiedUpdate(appURL: newApp, version: version), workDirectory: work)
        #expect(helper.lifelineIsOpen, "the write end stays open while Gesto runs")

        // When Gesto exits its descriptors close; releasing the installer stands in for that.
        installer = nil
        #expect(!helper.lifelineIsOpen, "the helper sees end of file once Gesto is gone")
    }

    @Test("if the helper cannot be started the swap is undone and the install fails")
    func helperFailureSwapsBack() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = FakeHelper(fails: true)
        let (installer, bundle, work, update) = try prepare(in: folder, helper: helper)
        defer { installer.discard(workDirectory: work) }

        await #expect(throws: UpdateInstallFailure.installFailed) {
            try await installer.install(update, workDirectory: work)
        }
        #expect(marker(of: bundle) == "A", "the old app is back")
        #expect(marker(of: update.appURL) == "B")
        #expect(helper.calls.count == 1)
    }

    @Test("a missing update fails the install and leaves the app alone")
    func missingUpdate() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = FakeHelper()
        let (installer, bundle, work, _) = try prepare(in: folder, helper: helper)
        defer { installer.discard(workDirectory: work) }
        let missing = VerifiedUpdate(appURL: work.appendingPathComponent("extracted/Missing.app"), version: version)

        await #expect(throws: UpdateInstallFailure.installFailed) {
            try await installer.install(missing, workDirectory: work)
        }
        #expect(marker(of: bundle) == "A")
        #expect(helper.calls.isEmpty, "no helper is started when nothing was swapped")
    }

    // MARK: checked again right before the swap

    @Test("an update changed after its verification is not swapped in")
    func updateChangedAfterVerification() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = FakeHelper()
        let (installer, bundle, work, update) = try prepare(in: folder, helper: helper)
        defer { installer.discard(workDirectory: work) }
        // Something running as the same user changes the verified app while the dialog is open.
        try SignedAppFixture.tamperWithExecutable(of: update.appURL)

        await #expect(throws: UpdateInstallFailure.installFailed) {
            try await installer.install(update, workDirectory: work)
        }
        #expect(marker(of: bundle) == "A", "the installed app is untouched")
        #expect(helper.calls.isEmpty)
    }

    @Test("an update whose version is not the verified one is not swapped in")
    func versionChangedAfterVerification() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = FakeHelper()
        let (installer, bundle, work, update) = try prepare(in: folder, helper: helper)
        defer { installer.discard(workDirectory: work) }
        let other = VerifiedUpdate(appURL: update.appURL, version: ReleaseVersion(major: 1, minor: 2, patch: 4)!)

        await #expect(throws: UpdateInstallFailure.installFailed) {
            try await installer.install(other, workDirectory: work)
        }
        #expect(marker(of: bundle) == "A")
        #expect(helper.calls.isEmpty)
    }

    @Test("without the running app's requirement nothing is swapped in")
    func noRequirementAtInstall() async throws {
        let folder = try makeFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let helper = FakeHelper()
        let bundle = try makeApp(at: folder.appendingPathComponent("Gesto.app"), marker: "A")
        let installer = makeInstaller(bundle: bundle, requirement: .some(nil), helper: helper)
        let work = try installer.makeWorkDirectory()
        defer { installer.discard(workDirectory: work) }
        let newApp = try makeApp(at: work.appendingPathComponent("extracted").appendingPathComponent("Gesto.app"), marker: "B")

        await #expect(throws: UpdateInstallFailure.installFailed) {
            try await installer.install(VerifiedUpdate(appURL: newApp, version: version), workDirectory: work)
        }
        #expect(marker(of: bundle) == "A")
        #expect(helper.calls.isEmpty)
    }
}
