import Foundation
import GestoCore
import Testing

@MainActor
@Suite("Global bindings re-recording")
struct GlobalBindingsReRecordingTests {
    private final class ChangeRecorder {
        var values: [GestoSettings] = []
    }

    private struct Fixture {
        let storage: InMemorySettingsStorage
        let settings: SettingsModel
        let source: FakeGestureCaptureSource
        let controller: GestureCaptureController
        let model: GlobalBindingsSettingsModel
        let changeRecorder: ChangeRecorder
    }

    private let left = Gesture(.left)
    private let right = Gesture(.right)
    private let down = Gesture(.down)
    private let leftDown = Gesture(.left, .down)
    private let downLeft = Gesture(.down, .left)
    private let upLeft = Gesture(.up, .left)
    private let defaults = ActionMap.globalDefaults

    private func makeFixture(canCapture: Bool = true, userShortcuts: [UserShortcut] = []) -> Fixture {
        let storage = InMemorySettingsStorage()
        let store = SettingsStore(storage: storage)
        if !userShortcuts.isEmpty {
            store.update { $0.userShortcuts = userShortcuts }
        }
        let settings = SettingsModel(store: store)
        let changeRecorder = ChangeRecorder()
        settings.onChange = { changeRecorder.values.append($0) }
        let source = FakeGestureCaptureSource()
        source.canCapture = canCapture
        let controller = GestureCaptureController()
        controller.attach(source)
        let model = GlobalBindingsSettingsModel(settings: settings, defaults: defaults, capture: controller)
        return Fixture(storage: storage, settings: settings, source: source, controller: controller, model: model, changeRecorder: changeRecorder)
    }

    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }

    @Test("1. Re-recording left as left-down moves binding and updates rows")
    func reRecordLeftAsLeftDown() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(left))
        #expect(f.model.recordingTarget == .row(left))
        #expect(f.model.isRecording)
        #expect(f.source.beginCount == 1)

        f.source.deliver(.gesture(leftDown))
        await settle()

        #expect(f.settings.globalBindingOverrides == [left: .removed, leftDown: .bound(.builtIn(.back))])
        let rows = f.model.rows
        let leftRow = rows.first { $0.gesture == left }
        let leftDownRow = rows.first { $0.gesture == leftDown }
        #expect(leftRow?.state == .removed)
        #expect(leftDownRow?.state == .added)
        #expect(f.model.hint == .init(
            target: .row(leftDown),
            text: "Gespeichert: ←↓ für „Zurück“.",
            isError: false
        ))
        #expect(f.model.pendingDuplicate == nil)
        #expect(f.model.recordingTarget == nil)
    }

    @Test("2. Re-recording the same gesture changes nothing and writes 0 times")
    func reRecordSameGestureIsIdempotent() async {
        let f = makeFixture()
        let beforeCount = f.changeRecorder.values.count
        f.model.toggleRecording(for: .row(left))
        f.source.deliver(.gesture(left))
        await settle()

        #expect(f.changeRecorder.values.count == beforeCount)
        #expect(f.model.hint == .init(
            target: .row(left),
            text: "Gespeichert: ← für „Zurück“.",
            isError: false
        ))
    }

    @Test("3. Conflict with existing binding shows conflict hint and changes nothing")
    func conflictShowsHintAndChangesNothing() async {
        let f = makeFixture()
        let beforeSettings = f.settings.settings
        f.model.toggleRecording(for: .row(left))
        f.source.deliver(.gesture(right))
        await settle()

        #expect(f.model.hint == .init(
            target: .row(left),
            text: "→ ist bereits belegt mit „Vorwärts“. Nichts wurde geändert.",
            isError: true
        ))
        #expect(f.settings.settings == beforeSettings)
    }

    @Test("4. Target already bound to same action shows sameActionHint and changes nothing")
    func targetAlreadyBoundToSameActionShowsHint() async {
        let f = makeFixture()
        f.settings.setGlobalBinding(.builtIn(.back), for: leftDown, defaults: defaults)
        let beforeSettings = f.settings.settings

        f.model.toggleRecording(for: .row(leftDown))
        f.source.deliver(.gesture(left))
        await settle()

        #expect(f.model.hint == .init(
            target: .row(leftDown),
            text: "← löst „Zurück“ schon aus. Nichts wurde geändert.",
            isError: true
        ))
        #expect(f.settings.settings == beforeSettings)
    }

    @Test("5. Target with unknown shortcut override is treated as occupied")
    func targetWithUnknownShortcutIsTreatedAsOccupied() async {
        let f = makeFixture()
        // Override directly in storage to simulate a tombstone/missing shortcut
        f.storage.data = try! GestoSettings(globalBindingOverrides: [downLeft: .bound(.userShortcut(id: "missing-id"))]).encodedData()
        let newStore = SettingsStore(storage: f.storage)
        let newSettings = SettingsModel(store: newStore)
        let controller = GestureCaptureController()
        let source = FakeGestureCaptureSource()
        controller.attach(source)
        let model = GlobalBindingsSettingsModel(settings: newSettings, defaults: defaults, capture: controller)

        model.toggleRecording(for: .row(left))
        source.deliver(.gesture(downLeft))
        await settle()

        #expect(model.hint == .init(
            target: .row(left),
            text: "↓← ist bereits belegt mit „Unbekanntes Kürzel“. Nichts wurde geändert.",
            isError: true
        ))
    }

    @Test("6. Click, overflow, or interruption reports corresponding error hint")
    func clickOverflowInterruptedReportsHints() async {
        let f = makeFixture()
        let before = f.settings.settings

        // Click
        f.model.toggleRecording(for: .row(left))
        f.source.deliver(.click)
        await settle()
        #expect(f.model.hint == .init(target: .row(left), text: GlobalBindingsSettingsModel.noGestureHint(for: .secondaryButtonDrag), isError: true))
        #expect(f.settings.settings == before)

        // Overflow
        f.model.toggleRecording(for: .row(left))
        f.source.deliver(.overflow)
        await settle()
        #expect(f.model.hint == .init(target: .row(left), text: GlobalBindingsSettingsModel.tooManyHint, isError: true))
        #expect(f.settings.settings == before)

        // Interrupted
        f.model.toggleRecording(for: .row(left))
        f.source.deliver(.interrupted)
        await settle()
        #expect(f.model.hint == .init(target: .row(left), text: GlobalBindingsSettingsModel.interruptedHint, isError: true))
        #expect(f.settings.settings == before)
    }

    @Test("7. canCapture false reports unavailableHint and resets target")
    func canCaptureFalseReportsUnavailable() {
        let f = makeFixture(canCapture: false)
        f.model.toggleRecording(for: .row(left))
        #expect(f.model.recordingTarget == nil)
        #expect(!f.model.isRecording)
        #expect(f.model.hint == .init(target: .row(left), text: GlobalBindingsSettingsModel.unavailableHint, isError: true))
    }

    @Test("8. Toggling same row twice cancels recording")
    func togglingSameRowTwiceCancels() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(left))
        #expect(f.model.isRecording)

        f.model.toggleRecording(for: .row(left))
        #expect(f.source.cancelCount == 1)
        #expect(!f.model.isRecording)
        #expect(f.model.recordingTarget == nil)

        // Delivery after cancel does not write
        f.source.deliver(.gesture(leftDown))
        await settle()
        #expect(f.settings.globalBindingOverrides.isEmpty)
        #expect(f.model.hint == nil)
    }

    @Test("9. Older session is ignored")
    func olderSessionIsIgnored() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(left)) // session 1
        f.source.deliver(.gesture(leftDown)) // enqueues session 1 callback
        f.model.cancelRecording() // advances to session 2
        f.model.toggleRecording(for: .row(right)) // advances to session 3
        #expect(f.model.recordingTarget == .row(right))

        await settle() // session 1 callback runs, discarded because current (1) != session (3)
        #expect(f.model.recordingTarget == .row(right))
        #expect(f.settings.globalBindingOverrides[left] == nil)
        #expect(f.model.hint == nil)
    }

    @Test("10. Removed rows and missing shortcut rows cannot be recorded")
    func removedAndMissingShortcutCannotBeRecorded() {
        let keys = KeyCombination(key: "x", modifiers: [.command])!
        let knownShortcut = UserShortcut(id: "known", title: "Known", keys: keys)!
        let f = makeFixture(userShortcuts: [knownShortcut])

        // Remove down
        f.settings.setGlobalBinding(nil, for: down, defaults: defaults)
        let free = Gesture(.right, .down, .right)
        // Add a missing shortcut
        f.settings.setGlobalBinding(.userShortcut(id: "missing"), for: free, defaults: defaults)
        // Add a changed row
        f.settings.setGlobalBinding(.builtIn(.redo), for: upLeft, defaults: defaults)
        // Add an added row
        f.settings.setGlobalBinding(.builtIn(.undo), for: leftDown, defaults: defaults)

        #expect(f.model.canRecord(down) == false)
        #expect(f.model.canRecord(free) == false)
        #expect(f.model.canRecord(left) == true)
        #expect(f.model.canRecord(upLeft) == true)
        #expect(f.model.canRecord(leftDown) == true)

        let initialBeginCount = f.source.beginCount
        f.model.toggleRecording(for: .row(down))
        #expect(f.source.beginCount == initialBeginCount)
        #expect(!f.model.isRecording)

        // Check isRecordable matches canRecord for all rows
        for row in f.model.rows {
            #expect(f.model.canRecord(row.gesture) == row.isRecordable)
        }
    }

    @Test("11. Mutations are blocked while a row recording runs")
    func mutationsBlockedWhileRecording() {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(left))
        #expect(f.model.isRecording)

        let before = f.settings.settings
        f.model.setAction(.builtIn(.redo), for: right)
        f.model.removeBinding(for: down)
        f.model.resetBinding(for: left)
        f.model.resetAll()

        #expect(f.settings.settings == before)
    }

    @Test("12. Starting row recording clears pendingDuplicate")
    func startingRowRecordingClearsPendingDuplicate() {
        let f = makeFixture()
        // Create duplicate
        f.model.setAction(.builtIn(.redo), for: upLeft)
        #expect(f.model.pendingDuplicate != nil)

        f.model.toggleRecording(for: .row(left))
        #expect(f.model.pendingDuplicate == nil)
    }

    @Test("13. Re-recording down as left-down updates openAppMenu intro")
    func reRecordingDownUpdatesAppMenuIntro() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(down))
        f.source.deliver(.gesture(leftDown))
        await settle()

        let gestures = f.settings.settings.globalGestures(for: .builtIn(.openAppMenu), defaults: defaults)
        #expect(gestures == [leftDown])
        let introText = AppMenuSettingsPane.intro(gestures: gestures)
        #expect(introText.contains("←↓"))
    }

    @Test("14. New SettingsModel on same storage reflects moved rows")
    func newSettingsModelOnSameStorageReflectsMovedRows() async {
        let f = makeFixture()
        f.model.toggleRecording(for: .row(left))
        f.source.deliver(.gesture(leftDown))
        await settle()

        let newStore = SettingsStore(storage: f.storage)
        let newSettings = SettingsModel(store: newStore)
        let controller = GestureCaptureController()
        let newModel = GlobalBindingsSettingsModel(settings: newSettings, defaults: defaults, capture: controller)

        let rows = newModel.rows
        #expect(rows.first { $0.gesture == left }?.state == .removed)
        #expect(rows.first { $0.gesture == leftDown }?.state == .added)
    }

    @Test("15. Re-recording an added gesture removes old gesture and adds new")
    func reRecordAddedGesture() async {
        let f = makeFixture()
        let free = Gesture(.right, .down, .right)
        f.settings.setGlobalBinding(.system(.volumeUp), for: free, defaults: defaults)
        let upDownUp = Gesture(.up, .down, .up)

        f.model.toggleRecording(for: .row(free))
        f.source.deliver(.gesture(upDownUp))
        await settle()

        #expect(f.settings.globalBindingOverrides[free] == nil)
        #expect(f.settings.globalBindingOverrides[upDownUp] == .bound(.system(.volumeUp)))
        let rows = f.model.rows
        #expect(rows.contains { $0.gesture == free } == false)
        #expect(rows.first { $0.gesture == upDownUp }?.state == .added)
    }

    @Test("16. Re-recording valid user shortcut formats hint with shortcut title")
    func reRecordValidUserShortcut() async {
        let keys = KeyCombination(key: "k", modifiers: [.command])!
        let shortcut = UserShortcut(id: "search", title: "Search", keys: keys)!
        let f = makeFixture(userShortcuts: [shortcut])
        f.settings.setGlobalBinding(.userShortcut(id: "search"), for: downLeft, defaults: defaults)
        let upDownUp = Gesture(.up, .down, .up)

        f.model.toggleRecording(for: .row(downLeft))
        f.source.deliver(.gesture(upDownUp))
        await settle()

        #expect(f.model.hint == .init(
            target: .row(upDownUp),
            text: "Gespeichert: ↑↓↑ für „Search“.",
            isError: false
        ))
    }

    @Test("17. Accessibility labels for record and cancel buttons")
    func recordButtonAccessibilityLabels() {
        let label = GlobalBindingsSettingsModel.recordAccessibilityLabel(gesture: left)
        #expect(label == "Geste nach links neu aufnehmen")
        #expect(GlobalBindingsSettingsModel.cancelRecordingAccessibilityLabel == "Aufnahme abbrechen")
    }
}
