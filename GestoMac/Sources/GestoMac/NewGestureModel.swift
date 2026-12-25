import Foundation
import GestoCore
import Observation

/// State of the dialog that creates a gesture. Nothing is stored before `save()`.
@MainActor
@Observable
final class NewGestureModel: Identifiable {
    struct Conflict: Equatable {
        let reference: ActionReference
        let title: String
    }

    struct Message: Equatable {
        let text: String
        let isError: Bool
    }

    private(set) var gesture: GestoGesture = .empty
    private(set) var action: NewGestureAction?
    private(set) var gestureMessage: Message?
    private(set) var actionMessage: Message?
    /// Name typed for a recorded shortcut.
    var shortcutTitle = ""
    /// Directions of the running stroke, `nil` without one.
    private var liveGesture: GestoGesture?
    /// `true` from the start of a stroke to its end, also before it has a direction.
    private var isDrawing = false
    /// The binding the user agreed to replace.
    private var agreedReference: ActionReference?

    @ObservationIgnored private let scope: GestureBindingScope
    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let defaults: ActionMap
    @ObservationIgnored private let appPicker: any ApplicationPicker
    @ObservationIgnored private var drawing: GestureDrawing
    @ObservationIgnored private let recorder: ShortcutKeyRecorder
    @ObservationIgnored private let makeID: () -> String
    /// Increments with every choice, so a late answer of the app panel is ignored.
    @ObservationIgnored private var appRequest = 0

    init(
        scope: GestureBindingScope,
        settings: SettingsModel,
        defaults: ActionMap,
        appPicker: any ApplicationPicker = OpenPanelApplicationPicker(
            message: GlobalBindingsSettingsModel.activateAppPickerMessage
        ),
        driver: ShortcutKeyDriver = .system,
        notificationCenter: NotificationCenter = .default,
        makeID: @escaping () -> String = { UUID().uuidString }
    ) {
        self.scope = scope
        self.settings = settings
        self.defaults = defaults
        self.appPicker = appPicker
        recorder = ShortcutKeyRecorder(driver: driver, notificationCenter: notificationCenter)
        self.makeID = makeID
        drawing = GestureDrawing(configuration: settings.settings.recognizerConfiguration)
    }

    // MARK: - Texts

    static var notRecognizedMessage: String {
        Localization.text(de: "Nicht erkannt, bitte noch einmal zeichnen.", en: "Not recognized, please draw again.")
    }

    static func conflictText(gesture: String, title: String) -> String {
        Localization.text(de: "\(gesture) ist belegt mit „\(title)“.", en: "\(gesture) is assigned to “\(title)”.")
    }

    static var replaceTitle: String { Localization.text(de: "Ersetzen", en: "Replace") }

    static func lockedText(gesture: String) -> String {
        Localization.text(
            de: "\(gesture) bestätigt „App beenden“ und lässt sich hier nicht belegen.",
            en: "\(gesture) confirms “Quit App” and cannot be assigned here."
        )
    }

    static func lockedForQuitText(gesture: String) -> String {
        Localization.text(
            de: "„App beenden“ lässt sich nicht auf \(gesture) legen. Diese Geste ist für die Bestätigung reserviert.",
            en: "“Quit App” cannot be assigned to \(gesture). This gesture is reserved for the confirmation."
        )
    }

    static func otherGesturesNote(title: String, gestures: String) -> String {
        Localization.text(
            de: "„\(title)“ liegt auch auf \(gestures). Alle diese Gesten lösen die Aktion aus.",
            en: "“\(title)” is also on \(gestures). All of these gestures trigger it."
        )
    }

    static var actionOffNote: String {
        Localization.text(
            de: "Diese Aktion ist ausgeschaltet. Sichern schaltet sie überall wieder ein.",
            en: "This action is off. Saving turns it on again everywhere."
        )
    }

    static var changedMeanwhileMessage: String {
        Localization.text(
            de: "Die Belegung hat sich geändert. Nichts wurde gesichert.",
            en: "The assignment has changed. Nothing was saved."
        )
    }

    static var actionMissingMessage: String {
        Localization.text(
            de: "Diese Aktion gibt es nicht mehr. Wähle eine andere.",
            en: "This action no longer exists. Choose a different one."
        )
    }

    static var scopeUnavailableMessage: String {
        Localization.text(
            de: "Dieses Profil kann gerade nicht geändert werden.",
            en: "This profile cannot be changed right now."
        )
    }

    static func reusedNote(title: String) -> String {
        Localization.text(de: "Das vorhandene Kürzel „\(title)“ wird verwendet.", en: "The existing shortcut “\(title)” is used.")
    }

    static var invalidNameMessage: String {
        Localization.text(
            de: "Dieser Name geht nicht. Er darf keine Steuerzeichen enthalten.",
            en: "This name cannot be used. It must not contain control characters."
        )
    }

    // MARK: - Reading

    /// The running stroke while there is one, else the chosen gesture.
    var displayedGesture: GestoGesture { liveGesture ?? gesture }

    /// The request `save()` sends for `action`.
    private func request(for action: NewGestureAction) -> NewGestureRequest {
        NewGestureRequest(
            scope: scope, gesture: gesture, action: action, shortcutTitle: shortcutTitle, replacing: agreedReference
        )
    }

    /// The reference saving would bind; `nil` without an action and for a shortcut that does not exist yet.
    private var reference: ActionReference? {
        switch action {
        case .existing(let reference):
            return reference
        case .recorded(let keys):
            return request(for: .recorded(keys)).reusedShortcut(in: settings.settings)
                .map { .userShortcut(id: $0.id) }
        case nil:
            return nil
        }
    }

    var actionTitle: String? {
        reference.map { ActionPresentation.title(for: $0, userShortcuts: settings.userShortcuts) }
    }

    var recordedKeysText: String? {
        guard case .recorded(let keys) = action else { return nil }
        return UserShortcutsSettingsModel.keysText(keys)
    }

    /// The name a recorded shortcut gets if the field stays empty.
    var suggestedTitle: String? {
        guard case .recorded(let keys) = action else { return nil }
        return settings.userShortcuts.first { $0.keys == keys }?.title ?? UserShortcutsSettingsModel.keysText(keys)
    }

    var nameMessage: Message? {
        guard let action, case .recorded = action, !request(for: action).hasValidTitle else { return nil }
        return Message(text: Self.invalidNameMessage, isError: true)
    }

    var isRecording: Bool { recorder.isRecording }

    /// The empty field asks for a stroke.
    var showsDrawingHint: Bool { gesture.isEmpty && !isDrawing }

    var choiceGroups: [GlobalBindingsSettingsModel.ChoiceGroup] { scope.choiceGroups(in: settings.settings) }

    private var isLocked: Bool {
        !gesture.isEmpty
            && NewGestureRequest.isLocked(gesture, for: reference, confirmation: settings.quitConfirmation)
    }

    var lockedMessage: String? {
        guard isLocked else { return nil }
        // With confirmation off, only "quit app" is kept away from the gesture.
        return settings.quitConfirmation.isEnabled
            ? Self.lockedText(gesture: gesture.description)
            : Self.lockedForQuitText(gesture: gesture.description)
    }

    /// What the gesture is bound to, if saving would take that away.
    var conflict: Conflict? {
        guard !gesture.isEmpty, !isLocked,
              let existing = scope.reference(for: gesture, in: settings.settings, defaults: defaults) else { return nil }
        if let reference, existing.matches(reference) { return nil }
        return Conflict(
            reference: existing,
            title: ActionPresentation.title(for: existing, userShortcuts: settings.userShortcuts)
        )
    }

    /// Consent for exactly the binding shown now.
    var isReplacing: Bool {
        get { conflict.map { $0.reference == agreedReference } ?? false }
        set { agreedReference = newValue ? conflict?.reference : nil }
    }

    /// The global action the new gesture hides in the profile's app.
    private var replacedGlobalNote: String? {
        guard scope != .global, !gesture.isEmpty, !isLocked, conflict == nil,
              let global = settings.globalBindings(defaults: defaults).action(for: gesture) else { return nil }
        return AppProfilesSettingsModel.overridesCaption(globalTitle: ActionPresentation.title(for: global))
    }

    /// What saving does besides adding the gesture.
    var notes: [String] {
        var notes = replacedGlobalNote.map { [$0] } ?? []
        guard let reference else { return notes }
        let others = scope.gestures(for: reference, in: settings.settings, defaults: defaults)
            .filter { $0 != gesture }
        if !others.isEmpty, let title = actionTitle {
            notes.append(Self.otherGesturesNote(title: title, gestures: others.map(\.description).joined(separator: ", ")))
        }
        if case .builtIn(let builtIn) = reference, !settings.isActionEnabled(builtIn) {
            notes.append(Self.actionOffNote)
        }
        if case .recorded = action, case .userShortcut(let id) = reference,
           let reused = settings.userShortcuts.first(where: { $0.id == id }) {
            notes.append(Self.reusedNote(title: reused.title))
        }
        return notes
    }

    var canSave: Bool {
        guard !gesture.isEmpty, action != nil, !isDrawing, !isRecording, !isLocked, nameMessage == nil else {
            return false
        }
        if case .existing(let chosen) = action, scope.boundAction(for: chosen, in: settings.settings) == nil {
            return false
        }
        return scope.canStore(in: settings.settings) && (conflict == nil || isReplacing)
    }

    // MARK: - Gesture

    func draw(_ phase: GestureDrawing.Phase, x: Double, y: Double) {
        switch phase {
        case .began: isDrawing = true
        case .ended, .cancelled: isDrawing = false
        case .moved: break
        }
        switch drawing.handle(phase, x: x, y: y) {
        case .none:
            if phase == .cancelled || phase == .began {
                liveGesture = nil
            }
        case .directions(let directions):
            liveGesture = directions
        case .finished(let capture):
            liveGesture = nil
            switch capture {
            case .gesture(let drawn):
                setGesture(drawn)
            case .click:
                gestureMessage = Message(text: Self.notRecognizedMessage, isError: true)
            case .overflow:
                gestureMessage = Message(text: GlobalBindingsSettingsModel.tooManyHint, isError: true)
            case .interrupted:
                break
            }
        }
    }

    func append(_ direction: Direction) {
        setGesture(GestureEntry.appending(direction, to: gesture, maximum: RecognizerConfiguration.defaultMaximumDirections))
    }

    func removeLast() {
        setGesture(GestureEntry.removingLast(from: gesture))
    }

    /// Every gesture input ends an earlier consent, also if the same gesture comes out.
    private func setGesture(_ new: GestoGesture) {
        gesture = new
        agreedReference = nil
        gestureMessage = nil
    }

    // MARK: - Action

    func choose(_ reference: ActionReference) {
        recorder.stop()
        shortcutTitle = ""
        appRequest += 1
        action = .existing(reference)
        actionMessage = nil
    }

    func pickApp() {
        // The key monitor would swallow what is typed in the panel.
        stopRecording()
        appRequest += 1
        let current = appRequest
        appPicker.pickApplication { [weak self] result in
            guard let self, current == self.appRequest else { return }
            switch result {
            case .cancelled:
                break
            case .invalid:
                self.actionMessage = Message(text: AppMenuSettingsModel.invalidAppMessage, isError: true)
            case .picked(let app):
                self.choose(.activateApp(app))
            }
        }
    }

    // MARK: - Shortcut

    /// Starts recording a shortcut, or cancels the running recording.
    func toggleRecording() {
        guard !isRecording else {
            stopRecording()
            return
        }
        // The newest input wins: an app panel that is still open may no longer answer.
        appRequest += 1
        actionMessage = Message(text: UserShortcutsSettingsModel.recordingPrompt, isError: false)
        let started = recorder.start { [weak self] event in
            self?.recorded(event)
        }
        if !started {
            actionMessage = Message(text: UserShortcutsSettingsModel.recordingUnavailable, isError: true)
        }
    }

    /// Ends a running recording; the action chosen before stays.
    func stopRecording() {
        guard isRecording else { return }
        recorder.stop()
        actionMessage = nil
    }

    private func recorded(_ event: ShortcutKeyRecorder.Event) {
        switch event {
        case .cancelled:
            actionMessage = nil
        case .rejected(let hint):
            actionMessage = Message(text: hint, isError: true)
        case .accepted(let keys):
            appRequest += 1
            action = .recorded(keys)
            actionMessage = nil
        }
    }

    // MARK: - Ending

    /// Stores the gesture. `true`: the dialog is done. `false`: nothing was changed.
    func save() -> Bool {
        guard !gesture.isEmpty, let action, !isDrawing, !isRecording else { return false }
        switch settings.apply(request(for: action), defaults: defaults, makeID: makeID) {
        case .saved:
            end()
            return true
        case .refused(.occupied):
            gestureMessage = Message(text: Self.changedMeanwhileMessage, isError: true)
        case .refused(.actionUnavailable):
            actionMessage = Message(text: Self.actionMissingMessage, isError: true)
        case .refused(.scopeUnavailable):
            actionMessage = Message(text: Self.scopeUnavailableMessage, isError: true)
        case .refused(.incomplete), .refused(.quitConfirmation), .refused(.invalidName):
            // The dialog already says why.
            break
        }
        return false
    }

    /// Stops a running recording and stroke and ignores late answers. Idempotent.
    func end() {
        recorder.stop()
        appRequest += 1
        _ = drawing.handle(.cancelled, x: 0, y: 0)
        liveGesture = nil
        isDrawing = false
    }
}
