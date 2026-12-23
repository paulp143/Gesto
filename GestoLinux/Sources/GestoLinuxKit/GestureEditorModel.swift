import GestoCore

/// One entry of the action list of the gesture dialog.
public struct ActionChoice: Equatable, Sendable {
    public let reference: ActionReference
    public let title: String
}

/// A key combination pressed in the gesture dialog and the name proposed for it.
public struct RecordedShortcut: Equatable, Sendable {
    public let keys: KeyCombination
    public let suggestedTitle: String

    public init(keys: KeyCombination, suggestedTitle: String) {
        self.keys = keys
        self.suggestedTitle = suggestedTitle
    }
}

public enum GestureSaveOutcome: Equatable, Sendable {
    case saved
    /// Nothing was changed; the dialog stays open and shows `message`.
    case refused(message: String)
}

/// The dialog that adds or changes a gesture, without GTK (issue #344): the gesture (drawn or built with the
/// direction buttons), the action or key combination, and what saving does.
public struct GestureEditorModel: Sendable {
    public enum Mode: Equatable, Sendable {
        case add
        case change(Gesture)
    }

    public static var notRecognizedMessage: String {
        Localization.text(de: "Nicht erkannt, bitte noch einmal zeichnen.", en: "Not recognized, please draw again.")
    }

    private let scope: GestureScope
    private let mode: Mode
    private var drawing: GestureDrawing
    /// The directions of the stroke under way, `nil` while the user does not draw.
    private var stroke: Gesture?
    private let disabledActions: Set<GestureAction>
    /// The settings the dialog opened with, for the notes.
    private let settings: GestoSettings

    public let choices: [ActionChoice]
    public private(set) var gesture: Gesture
    public private(set) var message: String?
    public private(set) var selectedChoice: Int?
    public private(set) var recorded: RecordedShortcut?

    public init(scope: GestureScope, mode: Mode, settings: GestoSettings) {
        self.scope = scope
        self.mode = mode
        disabledActions = settings.disabledActions
        self.settings = settings
        drawing = GestureDrawing(configuration: settings.recognizerConfiguration)
        choices = Self.choices(scope, settings)
        switch mode {
        case .add:
            gesture = .empty
        case .change(let original):
            gesture = original
            if let reference = scope.performableReference(for: original, in: settings) {
                selectedChoice = choices.firstIndex { $0.reference == reference }
            }
        }
    }

    private static func choices(_ scope: GestureScope, _ settings: GestoSettings) -> [ActionChoice] {
        let builtIns = GestureAction.allCases.map { ActionReference.builtIn($0) }
        let system = SystemFunction.allCases.map { ActionReference.system($0) }
        let shortcuts = settings.userShortcuts.map { ActionReference.userShortcut(id: $0.id) }
        return (builtIns + system + shortcuts + scope.ownShortcuts).compactMap { reference in
            guard let bound = scope.boundAction(for: reference, in: settings), LinuxActionMap.isPerformable(bound) else {
                return nil
            }
            return ActionChoice(reference: reference, title: LinuxActionPresentation.title(for: bound))
        }
    }

    public var windowTitle: String {
        switch mode {
        case .add: Localization.text(de: "Neue Geste", en: "New Gesture")
        case .change: Localization.text(de: "Geste ändern", en: "Change Gesture")
        }
    }

    /// The gesture to show: the one being drawn, else the chosen one.
    public var displayedGesture: Gesture { stroke ?? gesture }

    /// What saving does besides the obvious.
    public var note: String? {
        var notes: [String] = []
        if let replaced = replacedGlobalTitle {
            notes.append(Localization.text(de: "ersetzt global: \(replaced)", en: "replaces global: \(replaced)"))
        }
        if let action = selectedBuiltIn, disabledActions.contains(action) {
            notes.append(Localization.text(
                de: "Diese Aktion ist ausgeschaltet. Speichern schaltet sie ein.",
                en: "This action is off. Saving turns it on."
            ))
        }
        return notes.isEmpty ? nil : notes.joined(separator: "\n")
    }

    /// In a profile, the global action this gesture hides in that app.
    private var replacedGlobalTitle: String? {
        guard scope != .global, !gesture.isEmpty,
              let reference = GestureScope.global.performableReference(for: gesture, in: settings),
              let bound = settings.boundAction(for: reference) else { return nil }
        return LinuxActionPresentation.title(for: bound)
    }

    private var selectedBuiltIn: GestureAction? {
        guard let selectedChoice, case .builtIn(let action) = choices[selectedChoice].reference else { return nil }
        return action
    }

    public var canSave: Bool { !gesture.isEmpty && (recorded != nil || selectedChoice != nil) }

    public mutating func draw(_ phase: GestureDrawing.Phase, x: Double, y: Double) {
        if phase == .began {
            message = nil
            stroke = nil
        }
        switch drawing.handle(phase, x: x, y: y) {
        case .none:
            if phase == .cancelled { stroke = nil }
        case .directions(let next):
            stroke = next
        case .finished(let capture):
            stroke = nil
            if case .gesture(let next) = capture {
                gesture = next
            } else {
                message = Self.notRecognizedMessage
            }
        }
    }

    public mutating func append(_ direction: Direction) {
        gesture = GestureEntry.appending(direction, to: gesture, maximum: RecognizerConfiguration.defaultMaximumDirections)
        message = nil
    }

    public mutating func removeLast() {
        gesture = GestureEntry.removingLast(from: gesture)
        message = nil
    }

    public mutating func choose(_ index: Int?) {
        selectedChoice = index.flatMap { choices.indices.contains($0) ? $0 : nil }
        recorded = nil
    }

    public mutating func record(_ shortcut: RecordedShortcut) {
        recorded = shortcut
        selectedChoice = nil
    }

    /// Writes the binding into `settings`, which the caller read just now: a gesture that got bound meanwhile is
    /// refused too. An empty name means the proposed one.
    public func save(shortcutTitle: String, in settings: inout GestoSettings) -> GestureSaveOutcome {
        guard canSave else {
            return .refused(message: Localization.text(de: "Wähle eine Geste und eine Aktion.", en: "Choose a gesture and an action."))
        }
        guard scope.isStorable(in: settings) else {
            return .refused(message: Localization.text(
                de: "Dieses Profil kann nicht geändert werden.", en: "This profile cannot be changed."))
        }
        let original: Gesture? = if case .change(let gesture) = mode { gesture } else { nil }
        if gesture != original, let taken = scope.performableReference(for: gesture, in: settings),
           let bound = scope.boundAction(for: taken, in: settings) {
            let arrows = LinuxActionPresentation.arrows(gesture)
            let title = LinuxActionPresentation.title(for: bound)
            return .refused(message: Localization.text(
                de: "\(arrows) ist bereits belegt mit „\(title)“. Nichts wurde geändert.",
                en: "\(arrows) is already bound to “\(title)”. Nothing changed."
            ))
        }
        var failed = false
        settings.changeDroppingReleasedShortcuts { settings in
            let reference: ActionReference
            if let recorded {
                let name = UserShortcut.normalizedTitle(shortcutTitle) ?? recorded.suggestedTitle
                guard let shortcut = settings.addUserShortcut(title: name, keys: recorded.keys) else {
                    failed = true
                    return
                }
                reference = .userShortcut(id: shortcut.id)
            } else if let selectedChoice {
                reference = choices[selectedChoice].reference
            } else {
                return
            }
            if let original, original != gesture { scope.bind(nil, to: original, in: &settings) }
            scope.bind(reference, to: gesture, in: &settings)
            if case .builtIn(let action) = reference { settings.setAction(action, enabled: true) }
        }
        guard !failed else {
            return .refused(message: Localization.text(de: "Der Name ist nicht gültig.", en: "The name is not valid."))
        }
        return .saved
    }
}
