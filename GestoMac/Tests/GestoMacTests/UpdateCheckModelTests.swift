import Foundation
import GestoCore
import Testing

@Suite("UpdateCheckModel")
@MainActor
struct UpdateCheckModelTests {
    private let current = ReleaseVersion(major: 0, minor: 2, patch: 0)

    private func makeSettings() -> SettingsModel {
        SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
    }

    private func makeModel(
        settings: SettingsModel,
        transport: FakeReleaseFeedTransport,
        opened: OpenedURLs = OpenedURLs(),
        install: UpdateInstallModel = makeTestInstallModel()
    ) -> UpdateCheckModel {
        let controller = UpdateCheckController(
            currentVersion: current,
            transport: transport,
            isEnabled: { settings.checksForUpdates }
        )
        return UpdateCheckModel(controller: controller, install: install, openURL: { opened.record($0) })
    }

    private func release(_ tag: String) throws -> ReleaseInfo {
        let version = try #require(ReleaseVersion(tag))
        let url = try #require(URL(string: "https://github.com/paulp143/Gesto/releases/tag/v\(version)"))
        return ReleaseInfo(version: version, pageURL: url)
    }

    @Test("with the default settings nothing is fetched, with the setting on it is")
    func defaultSettingsNeverFetch() async {
        let settings = makeSettings()
        let transport = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0")))
        let model = makeModel(settings: settings, transport: transport)
        #expect(settings.checksForUpdates == false)
        await model.checkAtLaunch()
        await model.checkNow()
        #expect(await transport.fetchCount == 0)
        #expect(model.state == .idle)
        settings.checksForUpdates = true
        await model.checkNow()
        #expect(await transport.fetchCount == 1)
    }

    @Test("the model mirrors the controller state")
    func mirrorsControllerState() async throws {
        let settings = makeSettings()
        settings.checksForUpdates = true
        let transport = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0")))
        let model = makeModel(settings: settings, transport: transport)
        await model.checkNow()
        #expect(model.state == .finished(.updateAvailable(try release("0.3.0"))))
        #expect(model.availableUpdate == (try release("0.3.0")))
    }

    @Test("every state has its text")
    func statusTextForEveryState() throws {
        let version = try #require(ReleaseVersion("0.2.0"))
        let info = try release("0.3.0")
        #expect(UpdateCheckModel.statusText(for: .idle) == nil)
        #expect(UpdateCheckModel.statusText(for: .checking) == "Suche nach Updates …")
        #expect(UpdateCheckModel.statusText(for: .finished(.upToDate(version))) == "Gesto ist aktuell (0.2.0).")
        #expect(UpdateCheckModel.statusText(for: .finished(.updateAvailable(info))) == "Gesto 0.3.0 ist verfügbar.")
        #expect(UpdateCheckModel.statusText(for: .finished(.noPublishedRelease)) == "Noch keine veröffentlichte Version gefunden.")
        #expect(UpdateCheckModel.statusText(for: .finished(.failed(.network))) == "Keine Verbindung zu GitHub. Später erneut versuchen.")
        #expect(UpdateCheckModel.statusText(for: .finished(.failed(.rateLimited))) == "GitHub begrenzt gerade die Anfragen. Später erneut versuchen.")
        #expect(UpdateCheckModel.statusText(for: .finished(.failed(.unexpectedResponse))) == "Die Antwort von GitHub war unerwartet.")
        #expect(UpdateCheckModel.statusText(for: .finished(.failed(.unknownCurrentVersion))) == "Die eigene Version ist unbekannt.")
    }

    @Test("the menu title names the new version")
    func menuTitleNamesVersion() throws {
        #expect(UpdateCheckModel.menuTitle(for: try release("0.3.0")) == "Update verfügbar: Gesto 0.3.0 …")
    }

    @Test("the hint explains the request and what GitHub sees")
    func toggleHintExplainsRequest() {
        #expect(UpdateCheckModel.toggleHint.contains("HTTPS"))
        #expect(UpdateCheckModel.toggleHint.contains("GitHub"))
        #expect(UpdateCheckModel.toggleHint.contains("IP-Adresse"))
    }

    @Test("the release page opens only when an update exists")
    func openReleasePageOnlyWithUpdate() async throws {
        let settings = makeSettings()
        settings.checksForUpdates = true
        let opened = OpenedURLs()
        let transport = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.1.0")))
        let model = makeModel(settings: settings, transport: transport, opened: opened)
        await model.checkNow()
        model.openReleasePage()
        #expect(opened.urls.isEmpty)

        let newer = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0")))
        let model2 = makeModel(settings: settings, transport: newer, opened: opened)
        await model2.checkNow()
        model2.openReleasePage()
        #expect(opened.urls == [try release("0.3.0").pageURL])
    }

    @Test("turning the setting off clears the hint")
    func turningOffClearsHint() async {
        let settings = makeSettings()
        settings.checksForUpdates = true
        let transport = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0")))
        let model = makeModel(settings: settings, transport: transport)
        await model.checkNow()
        #expect(model.availableUpdate != nil)
        settings.checksForUpdates = false
        model.settingsDidChange(settings.settings)
        #expect(model.availableUpdate == nil)
        #expect(model.state == .idle)
    }

    @Test("only a change of the update check setting reaches the controller")
    func unrelatedSettingsChangesAreIgnored() async throws {
        let settings = makeSettings()
        settings.checksForUpdates = true
        let transport = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0")))
        let model = makeModel(settings: settings, transport: transport)
        await model.checkNow()
        #expect(model.availableUpdate != nil)
        // An unrelated change while the setting is still on keeps the hint.
        model.settingsDidChange(settings.settings)
        #expect(model.availableUpdate != nil)
        // Switching off clears it, and a later unrelated change does not bring anything back.
        settings.checksForUpdates = false
        model.settingsDidChange(settings.settings)
        #expect(model.state == .idle)
        model.settingsDidChange(settings.settings)
        #expect(model.state == .idle)
    }

    @Test("the production wiring fetches nothing with the default settings")
    func liveWiringDefaultSettingsNeverFetch() async {
        let settings = makeSettings()
        let transport = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0")))
        let model = UpdateCheckModel.live(
            settings: settings,
            infoDictionary: ["CFBundleShortVersionString": "0.2.0"],
            transport: transport
        )
        await model.checkAtLaunch()
        await model.checkNow()
        #expect(await transport.fetchCount == 0)
        #expect(model.state == .idle)
        settings.checksForUpdates = true
        await model.checkNow()
        #expect(await transport.fetchCount == 1)
        #expect(model.availableUpdate != nil)
    }

    @Test("the production wiring treats a released settings model as off")
    func liveWiringWithReleasedSettingsIsOff() async {
        var settings: SettingsModel? = makeSettings()
        settings?.checksForUpdates = true
        let transport = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0")))
        let model = UpdateCheckModel.live(
            settings: settings!,
            infoDictionary: ["CFBundleShortVersionString": "0.2.0"],
            transport: transport
        )
        settings = nil
        await model.checkNow()
        #expect(await transport.fetchCount == 0)
    }

    @Test("the production wiring does not fetch without a valid app version")
    func liveWiringWithoutVersionDoesNotFetch() async {
        let settings = makeSettings()
        settings.checksForUpdates = true
        let transport = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0")))
        for info: [String: Any]? in [nil, [:], ["CFBundleShortVersionString": "0.2"]] {
            let model = UpdateCheckModel.live(settings: settings, infoDictionary: info, transport: transport)
            await model.checkNow()
            #expect(model.state == .finished(.failed(.unknownCurrentVersion)))
        }
        #expect(await transport.fetchCount == 0)
    }

    @Test("Jetzt prüfen is disabled while the setting is off or a check runs")
    func checkNowDisabledPredicate() {
        #expect(UpdateCheckModel.checkNowDisabled(settingEnabled: false, state: .idle))
        #expect(UpdateCheckModel.checkNowDisabled(settingEnabled: false, state: .checking))
        #expect(UpdateCheckModel.checkNowDisabled(settingEnabled: true, state: .checking))
        #expect(!UpdateCheckModel.checkNowDisabled(settingEnabled: true, state: .idle))
        #expect(!UpdateCheckModel.checkNowDisabled(settingEnabled: true, state: .finished(.noPublishedRelease)))
    }

    @Test("the binding persists the setting")
    func bindingPersists() {
        let storage = InMemorySettingsStorage()
        let settings = SettingsModel(store: SettingsStore(storage: storage))
        settings.checksForUpdates = true
        #expect(settings.settings.checksForUpdates)
        #expect(GestoSettings.decoded(from: storage.data).checksForUpdates)
    }

    // MARK: Install (issue #196)

    private func installable() -> ReleaseInfo {
        ReleaseInfo(
            version: ReleaseVersion(major: 0, minor: 3, patch: 0)!,
            pageURL: URL(string: "https://github.com/paulp143/Gesto/releases/tag/v0.3.0")!,
            installArchive: ReleaseAsset(id: 13, size: 2_500_000)
        )
    }

    @Test("the model owns the install model that the views use")
    func ownsTheInstallModel() {
        let install = makeTestInstallModel()
        let model = makeModel(
            settings: makeSettings(),
            transport: FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0"))),
            install: install
        )
        #expect(model.install === install)
    }

    @Test("switching the update setting off also clears the install, here a failure")
    func settingOffClearsTheInstall() async {
        let settings = makeSettings()
        settings.checksForUpdates = true
        let rig = makeTestInstallRig(downloadFailure: .network)
        defer { rig.installer.cleanup() }
        let model = makeModel(
            settings: settings,
            transport: FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0"))),
            install: rig.model
        )
        await rig.model.install(installable())
        #expect(rig.model.state == .failed(.network))
        settings.checksForUpdates = false
        model.settingsDidChange(settings.settings)
        #expect(rig.model.state == .idle)
    }

    @Test("other settings changes do not reach the install")
    func otherSettingsChangesAreIgnored() async {
        let settings = makeSettings()
        settings.checksForUpdates = true
        let rig = makeTestInstallRig(downloadFailure: .network)
        defer { rig.installer.cleanup() }
        let model = makeModel(
            settings: settings,
            transport: FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0"))),
            install: rig.model
        )
        model.settingsDidChange(settings.settings)
        await rig.model.install(installable())
        #expect(rig.model.state == .failed(.network))
        // The same value again, with the update setting unchanged: the failure stays.
        model.settingsDidChange(settings.settings)
        #expect(rig.model.state == .failed(.network))
    }

    @Test("a new check clears the error of an earlier install")
    func checkNowClearsAnInstallFailure() async {
        let settings = makeSettings()
        settings.checksForUpdates = true
        let rig = makeTestInstallRig(downloadFailure: .network)
        defer { rig.installer.cleanup() }
        let model = makeModel(
            settings: settings,
            transport: FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0"))),
            install: rig.model
        )
        await rig.model.install(installable())
        #expect(rig.model.state == .failed(.network))
        await model.checkNow()
        #expect(rig.model.state == .idle)
    }

    @Test("a new check does not interrupt an install that is running")
    func checkNowLeavesARunningInstallAlone() async {
        let settings = makeSettings()
        settings.checksForUpdates = true
        let rig = makeTestInstallRig()
        defer { rig.installer.cleanup() }
        let model = makeModel(
            settings: settings,
            transport: FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0"))),
            install: rig.model
        )
        await rig.model.install(installable())
        #expect(rig.model.state == .installing)
        await model.checkNow()
        #expect(rig.model.state == .installing)
    }

    @Test("Jetzt prüfen is disabled while an install is busy")
    func checkNowDisabledWhileInstalling() {
        #expect(UpdateCheckModel.checkNowDisabled(settingEnabled: true, state: .idle, installBusy: true))
        #expect(!UpdateCheckModel.checkNowDisabled(settingEnabled: true, state: .idle, installBusy: false))
        // The default is "not busy", so the existing callers keep their meaning.
        #expect(!UpdateCheckModel.checkNowDisabled(settingEnabled: true, state: .idle))
    }

    @Test("the hint says that a download happens only on the button")
    func hintMentionsTheInstallButton() {
        #expect(UpdateCheckModel.toggleHint.contains("Jetzt installieren"))
        #expect(UpdateCheckModel.toggleHint.contains("IP-Adresse"))
    }

    @Test("the production wiring builds an install model that starts idle")
    func liveBuildsAnInstallModel() {
        let settings = makeSettings()
        let model = UpdateCheckModel.live(
            settings: settings,
            infoDictionary: ["CFBundleShortVersionString": "0.2.0"],
            transport: FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0")))
        )
        #expect(model.install.state == .idle)
        #expect(!model.install.isBusy)
    }

    @Test("a new check leaves a running download alone")
    func checkNowLeavesADownloadAlone() async {
        let settings = makeSettings()
        settings.checksForUpdates = true
        let rig = makeBusyInstallRig()
        defer { rig.installer.cleanup() }
        let model = makeModel(
            settings: settings,
            transport: FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v0.3.0"))),
            install: rig.model
        )
        let release = installable()
        let task = Task { await rig.model.install(release) }
        let deadline = ContinuousClock.now + .seconds(5)
        while !rig.model.isBusy && ContinuousClock.now < deadline { await Task.yield() }
        #expect(rig.model.isBusy)

        await model.checkNow()
        #expect(rig.model.isBusy, "the download goes on")
        #expect(await rig.downloader.started == 1)

        rig.model.cancel()
        await task.value
    }

    @MainActor
    @Test("English texts")
    func englishTexts() {
        Localization.$override.withValue(.english) {
            #expect(UpdateCheckModel.toggleTitle == "Check for Updates")
            #expect(UpdateCheckModel.checkNowTitle == "Check Now")
            #expect(UpdateCheckModel.statusText(for: .checking) == "Checking for updates …")
            #expect(UpdateCheckModel.statusText(for: .finished(.failed(.network))) == "No connection to GitHub. Try again later.")
        }
    }
}
