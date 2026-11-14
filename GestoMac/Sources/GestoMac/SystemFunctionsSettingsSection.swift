import GestoCore
import Observation
import os
import SwiftUI

/// Logic of the "Systemfunktionen" section (issue #25): recording a gesture for a system function,
/// judging it against the current bindings and storing it. No views, so it is unit-tested with a
/// fake capture source.
@MainActor
@Observable
final class SystemFunctionSettingsModel {
    /// Feedback line under the row of `function`.
    struct Hint: Equatable {
        let function: SystemFunction
        let text: String
        let isError: Bool
    }

    /// The function whose gesture is being recorded, `nil` if none.
    private(set) var recordingFunction: SystemFunction?
    private(set) var hint: Hint?

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let defaults: ActionMap
    @ObservationIgnored private let capture: GestureCaptureController
    /// Counts every start and cancel. A result that arrives for an older session is ignored, so a
    /// deferred result after a cancel never writes.
    @ObservationIgnored private var session = 0
    nonisolated private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "gesture")

    init(settings: SettingsModel, defaults: ActionMap, capture: GestureCaptureController) {
        self.settings = settings
        self.defaults = defaults
        self.capture = capture
    }

    // MARK: - German texts

    static let title = "Systemfunktionen"
    static let recordButton = "Aufnehmen"
    static let cancelButton = "Abbrechen"
    static let clearButton = "Entfernen"
    static let unbound = "Nicht belegt"
    static let recordingHint = "Zeichne jetzt die Geste mit gedrückter rechter Maustaste. Escape bricht ab."
    static let noGestureHint = "Keine Geste erkannt. Halte die rechte Maustaste gedrückt und ziehe in mindestens eine Richtung."
    static let tooManyHint = "Zu viele Richtungen (höchstens 8)."
    static let interruptedHint = "Aufnahme abgebrochen, weil die Gestenerkennung gestoppt wurde."
    static let unavailableHint = "Aufnehmen geht nur, während Gesten erkannt werden (Allgemein) und die Berechtigung erteilt ist."
    static let footer = "Systemfunktionen haben keine Standardgeste. Eine bereits belegte Geste wird abgelehnt. In Apps mit eigenem Profil (z. B. VS Code, Finder) gilt dort die Geste des Profils."

    static func conflictHint(gesture: String, actionTitle: String) -> String {
        "\(gesture) ist bereits belegt mit „\(actionTitle)“. Nichts wurde geändert."
    }

    static func savedHint(gesture: String, functionTitle: String) -> String {
        "Gespeichert: \(gesture) für „\(functionTitle)“."
    }

    static func shadowedCaption(title: String) -> String {
        "wird von „\(title)“ überdeckt"
    }

    // MARK: - Reading

    /// The stored gesture of `function`, `nil` if unbound.
    func gesture(for function: SystemFunction) -> GestoGesture? {
        settings.systemFunctionGestures[function]
    }

    /// The global bindings as they apply now: the defaults plus the stored system gestures.
    private var effectiveBindings: ActionBindings {
        ActionBindings.global(defaults: defaults, systemFunctions: settings.systemFunctionGestures)
    }

    /// Title of the action that hides the stored gesture of `function` (a default, or an earlier
    /// function with the same gesture), `nil` if the stored gesture is effective or none is stored.
    func shadowingTitle(for function: SystemFunction) -> String? {
        guard let gesture = gesture(for: function),
              let effective = effectiveBindings.action(for: gesture),
              effective != .system(function) else { return nil }
        return ActionPresentation.title(for: effective)
    }

    // MARK: - Recording

    /// Starts recording `function`, or cancels the recording if it is the one running.
    func toggleRecording(for function: SystemFunction) {
        if recordingFunction == function {
            cancelRecording()
            return
        }
        session += 1
        let current = session
        hint = nil
        let started = capture.beginCapture { [weak self] result in
            self?.finish(result, for: function, session: current)
        }
        guard started else {
            recordingFunction = nil
            hint = Hint(function: function, text: Self.unavailableHint, isError: true)
            return
        }
        recordingFunction = function
    }

    /// Cancels a running recording. Its result is ignored.
    func cancelRecording() {
        session += 1
        guard recordingFunction != nil else { return }
        capture.cancelCapture()
        recordingFunction = nil
        hint = nil
    }

    /// Unbinds `function`.
    func clearGesture(for function: SystemFunction) {
        settings.setGesture(nil, for: function)
        if hint?.function == function { hint = nil }
    }

    private func finish(_ result: GestureCapture, for function: SystemFunction, session current: Int) {
        guard current == session, recordingFunction == function else { return }
        recordingFunction = nil
        let assignment = GestureAssignment.evaluate(result, for: function, globalBindings: effectiveBindings)
        let name = ActionPresentation.title(for: function)
        switch assignment {
        case .accepted(let gesture):
            settings.setGesture(gesture, for: function)
            hint = Hint(
                function: function,
                text: Self.savedHint(gesture: gesture.description, functionTitle: name),
                isError: false
            )
            Self.logger.info("Recorded \(gesture.description, privacy: .private) for \(function.rawValue, privacy: .public)")
        case .conflict(let gesture, let existing):
            hint = Hint(
                function: function,
                text: Self.conflictHint(gesture: gesture.description, actionTitle: ActionPresentation.title(for: existing)),
                isError: true
            )
            Self.logger.info("Recording for \(function.rawValue, privacy: .public) rejected: gesture already bound")
        case .noGesture:
            hint = Hint(function: function, text: Self.noGestureHint, isError: true)
        case .tooManyDirections:
            hint = Hint(function: function, text: Self.tooManyHint, isError: true)
        case .interrupted:
            hint = Hint(function: function, text: Self.interruptedHint, isError: true)
        }
    }
}

/// "Systemfunktionen" section of the gestures tab: one row per function with its gesture, a
/// record button and a clear button. Layout only. No animation, no timers.
struct SystemFunctionsSection: View {
    let model: SystemFunctionSettingsModel

    var body: some View {
        Section {
            ForEach(SystemFunction.allCases, id: \.self) { function in
                SystemFunctionRow(function: function, model: model)
            }
        } header: {
            Text(SystemFunctionSettingsModel.title)
        } footer: {
            Text(SystemFunctionSettingsModel.footer)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

private struct SystemFunctionRow: View {
    let function: SystemFunction
    let model: SystemFunctionSettingsModel

    private var isRecording: Bool { model.recordingFunction == function }
    private var otherRowIsRecording: Bool { model.recordingFunction != nil && !isRecording }
    private var title: String { ActionPresentation.title(for: function) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                badge
                Text(title)
                if let shadow = model.shadowingTitle(for: function) {
                    Text(SystemFunctionSettingsModel.shadowedCaption(title: shadow))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if isRecording {
                    Button(SystemFunctionSettingsModel.cancelButton) { model.toggleRecording(for: function) }
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button(SystemFunctionSettingsModel.recordButton) { model.toggleRecording(for: function) }
                        .disabled(otherRowIsRecording)
                }
                if model.gesture(for: function) != nil {
                    Button(SystemFunctionSettingsModel.clearButton) { model.clearGesture(for: function) }
                        .disabled(model.recordingFunction != nil)
                }
            }
            if isRecording {
                Text(SystemFunctionSettingsModel.recordingHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let hint = model.hint, hint.function == function {
                Text(hint.text)
                    .font(.callout)
                    .foregroundStyle(hint.isError ? Color.red : Color.secondary)
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var badge: some View {
        if let gesture = model.gesture(for: function) {
            Text(gesture.description)
                .font(.body.weight(.semibold))
                .frame(minWidth: 36)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                .accessibilityLabel("\(title): \(GesturePresentation.accessibilityLabel(for: gesture))")
        } else {
            Text(SystemFunctionSettingsModel.unbound)
                .foregroundStyle(.secondary)
                .accessibilityLabel("\(title): nicht belegt")
        }
    }
}
