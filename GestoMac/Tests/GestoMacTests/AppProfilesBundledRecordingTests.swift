import Foundation
import GestoCore
import Testing

@MainActor
@Suite("App profiles bundled recording")
struct AppProfilesBundledRecordingTests {
    private struct Fixture {
        let settings: SettingsModel
        let source: FakeGestureCaptureSource
        let model: AppProfilesSettingsModel
        let base: BundledProfileBase
    }

    private let reloadWindow = CustomAction(title: "Reload Window", keys: KeyCombination(key: "r", modifiers: [.command])!)
    private let toggleTerminal = CustomAction(title: "Toggle Terminal", keys: KeyCombination(key: "`", modifiers: [.control])!)

    private var vscodeProfile: ActionProfile {
        ActionProfile(
            bundleIdentifier: "com.microsoft.VSCode",
            source: "com.microsoft.VSCode.json",
            bindings: ActionBindings([
                Gesture(.down, .up): .custom(reloadWindow),
                Gesture(.up, .down): .custom(toggleTerminal)
            ])
        )
    }

    private func makeFixture(canCapture: Bool = true) -> Fixture {
        let settings = SettingsModel(store: SettingsStore(storage: InMemorySettingsStorage()))
        let source = FakeGestureCaptureSource()
        source.canCapture = canCapture
        let controller = GestureCaptureController()
        controller.attach(source)
        let profile = vscodeProfile
        let base = BundledProfileBase(profile)
        let model = AppProfilesSettingsModel(
            settings: settings,
            defaults: .globalDefaults,
            capture: controller,
            picker: FakeApplicationPicker(),
            bundledProfiles: [profile],
            appName: { _ in "Visual Studio Code" }
        )
        model.select("com.microsoft.vscode")
        return Fixture(settings: settings, source: source, model: model, base: base)
    }

    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    @Test("re-recording a standard row moves binding and leaves tombstone on source")
    func reRecordStandardRow() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        #expect(f.source.beginCount == 1)

        f.source.deliver(.gesture(Gesture(.up, .right)))
        await settle()

        let sourceRow = f.model.rows.first { $0.gesture == Gesture(.down, .up) }
        #expect(sourceRow?.state == .removed)
        #expect(sourceRow?.actionTitle == "Reload Window")

        let targetRow = f.model.rows.first { $0.gesture == Gesture(.up, .right) }
        #expect(targetRow?.state == .added)
        #expect(targetRow?.actionTitle == "Reload Window")

        #expect(f.model.hint?.isError == false)
        #expect(f.model.hint?.target == .row(Gesture(.up, .right)))
    }

    @Test("re-recording onto a gesture occupied in profile reports conflict hint")
    func reRecordOccupiedInProfile() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        f.source.deliver(.gesture(Gesture(.up, .down)))
        await settle()

        #expect(f.model.hint?.isError == true)
        #expect(f.model.hint?.target == .row(Gesture(.down, .up)))

        let sourceRow = f.model.rows.first { $0.gesture == Gesture(.down, .up) }
        #expect(sourceRow?.state == .standard)
    }

    @Test("re-recording onto a gesture occupied only globally is accepted")
    func reRecordOccupiedOnlyGloballyAccepted() async {
        let f = makeFixture()
        // Gesture(.left) is global Back, not used in VS Code profile.
        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        f.source.deliver(.gesture(Gesture(.left)))
        await settle()

        #expect(f.model.hint?.isError == false)
        #expect(f.model.hint?.target == .row(Gesture(.left)))

        let targetRow = f.model.rows.first { $0.gesture == Gesture(.left) }
        #expect(targetRow?.state == .added)
        #expect(targetRow?.actionTitle == "Reload Window")
    }

    @Test("adding gesture waits then choosing profile shortcut stores and shows saved hint")
    func addGestureStoresProfileShortcut() async {
        let f = makeFixture()
        // Remove Gesture(.down, .up) so Reload Window is not currently bound elsewhere.
        f.model.removeBinding(for: Gesture(.down, .up))

        f.model.startAddingGesture()
        #expect(f.source.beginCount == 1)

        f.source.deliver(.gesture(Gesture(.right)))
        await settle()
        #expect(f.model.pendingGesture == Gesture(.right))

        f.model.choosePendingAction(.profileShortcut(title: "Reload Window"))
        #expect(f.model.pendingGesture == nil)
        #expect(f.model.hint?.isError == false)
        #expect(f.model.hint?.target == .newBinding)
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.savedHint(
            gesture: Gesture(.right).description,
            actionTitle: "Reload Window"
        ))

        let row = f.model.rows.first { $0.gesture == Gesture(.right) }
        #expect(row?.state == .added)
        #expect(row?.actionTitle == "Reload Window")
    }

    @Test("adding gesture on occupied profile gesture gives conflict")
    func addGestureOccupiedProfileGesture() async {
        let f = makeFixture()
        f.model.startAddingGesture()
        f.source.deliver(.gesture(Gesture(.down, .up)))
        await settle()

        #expect(f.model.pendingGesture == nil)
        #expect(f.model.hint?.isError == true)
        #expect(f.model.hint?.target == .newBinding)
    }

    @Test("recording does not start when profile is disabled")
    func disabledProfileStopsRecording() {
        let f = makeFixture()
        f.settings.setBundledProfileEnabled(false, base: f.base)

        let initialBeginCount = f.source.beginCount

        f.model.startAddingGesture()
        #expect(f.source.beginCount == initialBeginCount)
        #expect(!f.model.isRecording)

        f.model.toggleRecording(for: .row(Gesture(.down, .up)))
        #expect(f.source.beginCount == initialBeginCount)
        #expect(!f.model.isRecording)
    }

    @Test("without a capture source recording does not start and shows unavailable hint")
    func unavailableCapture() {
        let f = makeFixture(canCapture: false)
        f.model.startAddingGesture()
        #expect(f.model.recordingTarget == nil)
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.unavailableHint)
        #expect(f.model.hint?.isError == true)
    }

    @Test("click, overflow and interruption give their refusal hints")
    func refusalHints() async {
        let f = makeFixture()
        f.model.startAddingGesture()
        f.source.deliver(.click)
        await settle()
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.noGestureHint(for: .secondaryButtonDrag))

        f.model.startAddingGesture()
        f.source.deliver(.overflow)
        await settle()
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.tooManyHint)

        f.model.startAddingGesture()
        f.source.deliver(.interrupted)
        await settle()
        #expect(f.model.hint?.text == GlobalBindingsSettingsModel.interruptedHint)
    }
}
