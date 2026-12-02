import Darwin
import Foundation
import GestoCore
import os

/// Replaces the running app with a verified update (issue #195). The swap is one atomic
/// `renamex_np(RENAME_SWAP)` while Gesto still runs; then the relaunch helper waits for Gesto to quit, removes
/// the old copy and opens the new one. Swapping before quitting keeps the old app in place if anything fails, and
/// lets the failure show in the settings instead of vanishing with the process. Release builds, signed with the
/// release certificate, can do this inside /Applications without a system prompt (spike of 2026-12-02, #195).
final class AppBundleInstaller: UpdateInstaller, Sendable {
    private let bundleURL: URL
    private let processIdentifier: Int32
    private let requirementText: @Sendable () -> String?
    private let openTool: URL
    private let launchHelper: @Sendable (RelaunchHelper.Arguments) throws -> FileHandle
    /// The write end of the helper's stdin. Gesto keeps it open until it exits; its end is the helper's signal.
    private let lifeline = OSAllocatedUnfairLock<FileHandle?>(initialState: nil)

    /// `bundleURL` is the running app (`Bundle.main.bundleURL`). `requirementText` tells whether it is
    /// release-signed (`RunningAppSigning.releaseRequirementText`). `launchHelper` and `openTool` are the seams
    /// for tests.
    init(
        bundleURL: URL,
        processIdentifier: Int32,
        requirementText: @escaping @Sendable () -> String?,
        openTool: URL = URL(fileURLWithPath: "/usr/bin/open"),
        launchHelper: @escaping @Sendable (RelaunchHelper.Arguments) throws -> FileHandle = RelaunchHelper.launch
    ) {
        self.bundleURL = bundleURL.resolvingSymlinksInPath()
        self.processIdentifier = processIdentifier
        self.requirementText = requirementText
        self.openTool = openTool
        self.launchHelper = launchHelper
    }

    /// Why this copy cannot replace itself, or nil. Reads attributes only: no network, no writing.
    func blocker() -> UpdateInstallBlocker? {
        let fileManager = FileManager.default
        // An unreadable volume flag counts as read-only: better the release page than a failed swap.
        let isReadOnly = (try? bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) ?? true
        // Renaming a directory needs write access to its parent folder and to the directory itself.
        let isWritable = fileManager.isWritableFile(atPath: bundleURL.deletingLastPathComponent().path)
            && fileManager.isWritableFile(atPath: bundleURL.path)
        return Self.blocker(
            bundlePath: bundleURL.path,
            isReleaseSigned: requirementText() != nil,
            isOnReadOnlyVolume: isReadOnly,
            isFolderWritable: isWritable
        )
    }

    /// The reason in this order: no release signature, running translocated, read-only volume, no write access.
    /// A translocated app runs from a randomized read-only copy, which Gatekeeper makes for an app that was
    /// never moved; there is no public header for the check, so the path is used.
    static func blocker(
        bundlePath: String,
        isReleaseSigned: Bool,
        isOnReadOnlyVolume: Bool,
        isFolderWritable: Bool
    ) -> UpdateInstallBlocker? {
        if !isReleaseSigned { return .notReleaseSigned }
        if bundlePath.contains("/AppTranslocation/") { return .translocated }
        if isOnReadOnlyVolume { return .readOnlyVolume }
        if !isFolderWritable { return .folderNotWritable }
        return nil
    }

    /// A new private directory on the volume of the app (`.itemReplacementDirectory` is made for exactly this),
    /// because the swap needs both folders on one volume.
    func makeWorkDirectory() throws -> URL {
        try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: bundleURL, create: true)
    }

    /// Swaps the app, then starts the helper. After the swap the new app is at the old location and the old one
    /// is inside the work directory, where the helper removes it. If the helper cannot be started, the swap is
    /// undone, so Gesto stays as it was.
    ///
    /// The update was verified before the confirmation dialog, which can stay open for minutes. Anything running as
    /// the same user could change the bundle meanwhile, so signature and version are checked again right before
    /// the swap, and the signature once more at its new place (a few milliseconds each).
    func install(_ update: VerifiedUpdate, workDirectory: URL) async throws {
        guard let requirement = requirementText(),
              UpdateArchiveVerifier.isSignatureValid(appURL: update.appURL, requirementText: requirement),
              UpdateArchiveVerifier.bundleVersion(of: update.appURL) == update.version
        else { throw UpdateInstallFailure.installFailed }
        try Self.swap(update.appURL, bundleURL)
        guard UpdateArchiveVerifier.isSignatureValid(appURL: bundleURL, requirementText: requirement) else {
            try? Self.swap(update.appURL, bundleURL)
            throw UpdateInstallFailure.installFailed
        }
        let arguments = RelaunchHelper.Arguments(
            processIdentifier: processIdentifier, appURL: bundleURL, workDirectory: workDirectory, openTool: openTool
        )
        do {
            let handle = try launchHelper(arguments)
            lifeline.withLock { $0 = handle }
        } catch {
            try? Self.swap(update.appURL, bundleURL)
            throw UpdateInstallFailure.installFailed
        }
    }

    func discard(workDirectory: URL) {
        try? FileManager.default.removeItem(at: workDirectory)
    }

    /// Exchanges two folders on one volume in a single step. Throws `.installFailed` if that is not possible; then
    /// nothing has changed.
    static func swap(_ first: URL, _ second: URL) throws {
        guard renamex_np(first.path, second.path, UInt32(RENAME_SWAP)) == 0 else {
            throw UpdateInstallFailure.installFailed
        }
    }
}
