import Foundation
import GestoCore
import Testing

@MainActor
@Suite("WorkspaceAppLauncher")
struct AppLauncherTests {
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!

    @MainActor
    private final class Recorder {
        var resolved: [String] = []
        var opened: [URL] = []
        var unavailableApps: [LauncherApp] = []
        var unavailable: Int { unavailableApps.count }
        var failsToOpen = false
    }

    private func launcher(_ recorder: Recorder, url: URL?) -> WorkspaceAppLauncher {
        WorkspaceAppLauncher(
            resolveURL: { recorder.resolved.append($0); return url },
            openApplication: { url, onFailure in
                recorder.opened.append(url)
                if recorder.failsToOpen { onFailure() }
            },
            onUnavailable: { recorder.unavailableApps.append($0) }
        )
    }

    @Test func aResolvedAppIsOpenedOnceWithItsURL() {
        let recorder = Recorder()
        let url = URL(fileURLWithPath: "/Applications/Safari.app")
        launcher(recorder, url: url).launch(safari)
        #expect(recorder.resolved == ["com.apple.Safari"])
        #expect(recorder.opened == [url])
        #expect(recorder.unavailable == 0)
    }

    @Test func anUnknownAppReportsUnavailableAndOpensNothing() {
        let recorder = Recorder()
        launcher(recorder, url: nil).launch(safari)
        #expect(recorder.opened.isEmpty)
        #expect(recorder.unavailable == 1)
    }

    @Test func aFailedOpenGivesTheSameFeedbackAsAMissingApp() {
        let recorder = Recorder()
        recorder.failsToOpen = true
        launcher(recorder, url: URL(fileURLWithPath: "/Applications/Broken.app")).launch(safari)
        #expect(recorder.opened.count == 1)
        #expect(recorder.unavailable == 1)
    }

    @Test func theRealLauncherReportsABogusBundleIdentifierAsUnavailable() {
        let recorder = Recorder()
        let launcher = WorkspaceAppLauncher(
            openApplication: { url, _ in recorder.opened.append(url) },
            onUnavailable: { recorder.unavailableApps.append($0) }
        )
        launcher.launch(LauncherApp(bundleIdentifier: "com.invalid.gesto.nonexistent", name: "Nope")!)
        #expect(recorder.opened.isEmpty)
        #expect(recorder.unavailable == 1)
    }

    @Test func theRealLauncherResolvesTheFinder() {
        let recorder = Recorder()
        let launcher = WorkspaceAppLauncher(
            openApplication: { url, _ in recorder.opened.append(url) },
            onUnavailable: { recorder.unavailableApps.append($0) }
        )
        launcher.launch(LauncherApp(bundleIdentifier: "com.apple.finder", name: "Finder")!)
        #expect(recorder.opened.count == 1)
        #expect(recorder.unavailable == 0)
    }

    @Test func unavailableReportsTheApp() {
        let missingRecorder = Recorder()
        launcher(missingRecorder, url: nil).launch(safari)
        #expect(missingRecorder.unavailableApps == [safari])

        let failedRecorder = Recorder()
        failedRecorder.failsToOpen = true
        launcher(failedRecorder, url: URL(fileURLWithPath: "/Applications/Broken.app")).launch(safari)
        #expect(failedRecorder.unavailableApps == [safari])
    }
}
