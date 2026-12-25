import Foundation
import GestoCore
import Testing

@MainActor
@Suite("App profiles recording")
struct AppProfilesRecordingTests {
    private struct Fixture {
        let settings: SettingsModel
        let source: FakeGestureCaptureSource
        let model: AppProfilesSettingsModel
    }

    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!

    private func makeFixture(canCapture: Bool = true) -> Fixture {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        settings.addAppProfile(LauncherApp(bundleIdentifier: "com.apple.Mail", name: "Mail")!, reservedBundleIdentifiers: [])
        let source = FakeGestureCaptureSource()
        source.canCapture = canCapture
        let controller = GestureCaptureController()
        controller.attach(source)
        let model = AppProfilesSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: controller,
            picker: FakeApplicationPicker(),
            bundledProfiles: [],
            appName: { _ in nil }
        )
        model.select("com.apple.safari")
        settings.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari")
        return Fixture(settings: settings, source: source, model: model)
    }

    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    @Test("click, overflow and interruption give their hints")
    func captureHints() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        f.source.deliver(.click)
        await settle()
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.noGestureHint(for: .secondaryButtonDrag))

        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        f.source.deliver(.overflow)
        await settle()
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.tooManyHint)

        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        f.source.deliver(.interrupted)
        await settle()
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.interruptedHint)
    }

    @Test("without a capture source the recording does not start")
    func unavailableCapture() {
        let f = makeFixture(canCapture: false)
        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        #expect(f.model.recordingTarget == nil)
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.unavailableHint)
    }

    @Test("re-recording a row moves its binding")
    func reRecordMoves() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        f.source.deliver(.gesture(Gesture(.up, .down, .up)))
        await settle()
        let profile = f.settings.settings.appProfile(forBundleIdentifier: "com.apple.Safari")
        #expect(profile?.bindingOverrides == [Gesture(.up, .down, .up): .bound(.builtIn(.undo))])
    }

    @Test("re-recording onto an occupied profile gesture is refused")
    func reRecordConflict() async {
        let f = makeFixture()
        f.settings.setAppProfileBinding(.builtIn(.redo), for: Gesture(.left, .down), bundleIdentifier: "com.apple.Safari")
        let before = f.settings.appProfiles
        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        f.source.deliver(.gesture(Gesture(.left, .down)))
        await settle()
        #expect(f.model.hint == .init(
            target: .row(Gesture(.down, .up)),
            text: GlobalBindingsSettingsModel.conflictHint(
                gesture: "←↓", actionTitle: ActionPresentation.title(for: GestureAction.redo)
            ),
            isError: true
        ))
        #expect(f.settings.appProfiles == before)
    }

    @Test("selecting another profile while recording cancels and ignores the late result")
    func selectCancels() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        f.model.select("com.apple.mail")
        #expect(f.source.cancelCount == 1)
        f.source.deliver(.gesture(Gesture(.down)))
        await settle()
        #expect(f.model.isRecording == false)
        #expect(f.settings.settings.appProfile(forBundleIdentifier: "com.apple.Safari")?.bindingOverrides
            == [Gesture(.down, .up): .bound(.builtIn(.undo))])
    }

    @Test("toggling the same target again cancels")
    func toggleCancels() {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        #expect(f.source.cancelCount == 1)
        #expect(f.model.isRecording == false)
    }
}

@MainActor
@Suite("App profiles late capture result")
struct AppProfilesLateResultTests {
    private let safari = LauncherApp(bundleIdentifier: "com.apple.Safari", name: "Safari")!

    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    @Test("a result queued before a profile switch is ignored by the session guard")
    func queuedResultIgnoredAfterSelect() async {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        settings.addAppProfile(safari, reservedBundleIdentifiers: [])
        settings.addAppProfile(LauncherApp(bundleIdentifier: "com.apple.Mail", name: "Mail")!, reservedBundleIdentifiers: [])
        let source = FakeGestureCaptureSource()
        let controller = GestureCaptureController()
        controller.attach(source)
        let model = AppProfilesSettingsModel(
            settings: settings, defaults: .globalDefaults, capture: controller,
            picker: FakeApplicationPicker(), bundledProfiles: [], appName: { _ in nil }
        )
        settings.setAppProfileBinding(.builtIn(.undo), for: Gesture(.down, .up), bundleIdentifier: "com.apple.Safari")
        model.select("com.apple.safari")
        model.toggleRecording(for: .row(Gesture(.down, .up)))
        // The stroke ends and its result is queued on the main actor; the user switches profile first.
        source.deliver(.gesture(Gesture(.down)))
        model.select("com.apple.mail")
        await settle()
        #expect(settings.settings.appProfile(forBundleIdentifier: "com.apple.Mail")?.bindingOverrides.isEmpty == true)
        #expect(settings.settings.appProfile(forBundleIdentifier: "com.apple.Safari")?.bindingOverrides
            == [Gesture(.down, .up): .bound(.builtIn(.undo))])
    }
}
