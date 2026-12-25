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
    /// Directions of the running stroke, `nil` without one.
    private var liveGesture: GestoGesture?
    /// The binding the user agreed to replace.
    private var agreedReference: ActionReference?

    @ObservationIgnored private let scope: GestureBindingScope
    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let defaults: ActionMap
    @ObservationIgnored private let appPicker: any ApplicationPicker
    @ObservationIgnored private var drawing: GestureDrawing
    /// Increments with every choice, so a late answer of the app panel is ignored.
    @ObservationIgnored private var appRequest = 0

    init(
        scope: GestureBindingScope,
        settings: SettingsModel,
        defaults: ActionMap,
        appPicker: any ApplicationPicker = OpenPanelApplicationPicker(
            message: GlobalBindingsSettingsModel.activateAppPickerMessage
        )
    ) {
        self.scope = scope
        self.settings = settings
        self.defaults = defaults
        self.appPicker = appPicker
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

    // MARK: - Reading

    /// The running stroke while there is one, else the chosen gesture.
    var displayedGesture: GestoGesture { liveGesture ?? gesture }

    private var reference: ActionReference? {
        switch action {
        case .existing(let reference): reference
        case nil: nil
        }
    }

    var actionTitle: String? {
        reference.map { ActionPresentation.title(for: $0, userShortcuts: settings.userShortcuts) }
    }

    var choiceGroups: [GlobalBindingsSettingsModel.ChoiceGroup] { scope.choiceGroups(in: settings.settings) }

    private var isLocked: Bool {
        !gesture.isEmpty
            && NewGestureRequest.isLocked(gesture, for: reference, confirmation: settings.quitConfirmation)
    }

    var lockedMessage: String? { isLocked ? Self.lockedText(gesture: gesture.description) : nil }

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

    /// What saving does besides adding the gesture.
    var notes: [String] {
        guard let reference else { return [] }
        var notes: [String] = []
        let others = scope.gestures(for: reference, in: settings.settings, defaults: defaults)
            .filter { $0 != gesture }
        if !others.isEmpty, let title = actionTitle {
            notes.append(Self.otherGesturesNote(title: title, gestures: others.map(\.description).joined(separator: ", ")))
        }
        if case .builtIn(let builtIn) = reference, !settings.isActionEnabled(builtIn) {
            notes.append(Self.actionOffNote)
        }
        return notes
    }

    var canSave: Bool {
        guard !gesture.isEmpty, let reference, !isLocked else { return false }
        return scope.canStore(in: settings.settings)
            && scope.boundAction(for: reference, in: settings.settings) != nil
            && (conflict == nil || isReplacing)
    }

    // MARK: - Gesture

    func draw(_ phase: GestureDrawing.Phase, x: Double, y: Double) {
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
        appRequest += 1
        action = .existing(reference)
        actionMessage = nil
    }

    func pickApp() {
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

    // MARK: - Ending

    /// Stores the gesture. `true`: the dialog is done. `false`: nothing was changed.
    func save() -> Bool {
        guard !gesture.isEmpty, let action else { return false }
        let request = NewGestureRequest(
            scope: scope, gesture: gesture, action: action, replacing: agreedReference
        )
        switch settings.apply(request, defaults: defaults) {
        case .saved:
            end()
            return true
        case .refused(.occupied):
            gestureMessage = Message(text: Self.changedMeanwhileMessage, isError: true)
        case .refused(.actionUnavailable):
            actionMessage = Message(text: Self.actionMissingMessage, isError: true)
        case .refused(.scopeUnavailable):
            actionMessage = Message(text: Self.scopeUnavailableMessage, isError: true)
        case .refused(.incomplete), .refused(.quitConfirmation):
            // The dialog already says why.
            break
        }
        return false
    }

    /// Stops a running stroke and ignores late answers. Idempotent.
    func end() {
        appRequest += 1
        _ = drawing.handle(.cancelled, x: 0, y: 0)
        liveGesture = nil
    }
}
