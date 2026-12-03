import Foundation
import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("UpdateStatusMapping")
struct UpdateStatusMappingTests {
    private let version = ReleaseVersion(major: 0, minor: 1, patch: 2)!
    private var info: ReleaseInfo {
        ReleaseInfo(version: version, pageURL: URL(string: "https://example.invalid/")!)
    }

    private func message(
        check: UpdateCheckState = .idle,
        install: UpdateInstallState = .idle,
        blocker: UpdateInstallBlocker? = nil,
        installable: Bool = true
    ) -> UpdateStatusMessage {
        UpdateStatusMapping.message(
            check: check, install: install, blocker: blocker, isDebianPackage: false, installable: installable
        )
    }

    @Test func eachCheckAndInstallStateMaps() {
        #expect(message(check: .idle).check == .idle)
        #expect(message(check: .checking).check == .checking)
        #expect(message(check: .finished(.upToDate(version))).check == .upToDate(version: "0.1.2"))
        #expect(message(check: .finished(.noPublishedRelease)).check == .noPublishedRelease)
        #expect(message(check: .finished(.failed(.network))).check == .failed(.network))
        #expect(message(check: .finished(.failed(.rateLimited))).check == .failed(.rateLimited))
        #expect(message(check: .finished(.failed(.unexpectedResponse))).check == .failed(.unexpectedResponse))
        #expect(message(check: .finished(.failed(.unknownCurrentVersion))).check == .failed(.unknownCurrentVersion))

        #expect(message(install: .idle).install == .idle)
        #expect(
            message(install: .downloading(UpdateDownloadProgress(receivedBytes: 5, totalBytes: 9))).install
                == .downloading(received: 5, total: 9)
        )
        #expect(message(install: .verifying).install == .verifying)
        #expect(message(install: .awaitingConfirmation(version)).install == .awaitingConfirmation(version: "0.1.2"))
        #expect(message(install: .installing).install == .installing)
        let failures: [(UpdateInstallFailure, UpdateStatusMessage.InstallFailure)] = [
            (.network, .network), (.unexpectedResponse, .unexpectedResponse), (.tooLarge, .tooLarge),
            (.invalidArchive, .invalidArchive), (.signatureInvalid, .signatureInvalid),
            (.versionMismatch, .versionMismatch), (.installFailed, .installFailed), (.storageFailed, .storageFailed),
        ]
        for (core, wire) in failures {
            #expect(message(install: .failed(core)).install == .failed(wire))
        }
    }

    @Test func blockersMap() {
        #expect(message(blocker: nil).blocker == .none)
        #expect(message(blocker: .systemManaged).blocker == .systemManaged)
        #expect(message(blocker: .notReleaseSigned).blocker == .notReleaseSigned)
        #expect(message(blocker: .readOnlyVolume).blocker == .readOnlyVolume)
        #expect(message(blocker: .translocated).blocker == .readOnlyVolume)
        #expect(message(blocker: .folderNotWritable).blocker == .folderNotWritable)
    }

    @Test func installableNeedsTheFlagAndNoBlocker() {
        let available = UpdateCheckState.finished(.updateAvailable(info))
        #expect(message(check: available, installable: true).check == .available(version: "0.1.2", installable: true))
        #expect(message(check: available, installable: false).check == .available(version: "0.1.2", installable: false))
        #expect(
            message(check: available, blocker: .systemManaged, installable: true).check
                == .available(version: "0.1.2", installable: false)
        )
    }

    @Test func debianFlagIsPassedOn() {
        let status = UpdateStatusMapping.message(
            check: .idle, install: .idle, blocker: .systemManaged, isDebianPackage: true, installable: false
        )
        #expect(status.isDebianPackage)
    }

    @Test func trayLabels() {
        let available = UpdateStatusMessage(
            check: .available(version: "0.1.2", installable: false), install: .idle, blocker: .none, isDebianPackage: false
        )
        #expect(UpdateStatusMapping.trayLabel(for: available) == "Update verfügbar: Gesto 0.1.2 …")
        let ready = UpdateStatusMessage(
            check: .available(version: "0.1.2", installable: true), install: .awaitingConfirmation(version: "0.1.2"),
            blocker: .none, isDebianPackage: false
        )
        #expect(UpdateStatusMapping.trayLabel(for: ready) == "Update bereit: Gesto 0.1.2 …")
        #expect(UpdateStatusMapping.trayLabel(for: .initial) == nil)
        let upToDate = UpdateStatusMessage(
            check: .upToDate(version: "0.1.2"), install: .idle, blocker: .none, isDebianPackage: false
        )
        #expect(UpdateStatusMapping.trayLabel(for: upToDate) == nil)
    }
}
