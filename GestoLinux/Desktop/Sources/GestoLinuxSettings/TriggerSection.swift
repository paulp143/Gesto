#if os(Linux)
import CGestoGtk
import Foundation
import GestoCore
import GestoLinuxKit

/// Holds the Swift closure behind the recorder's callback. Retained while GTK can call the recorder, released by
/// `gesto_trigger_capture_stop`.
final class TriggerCaptureBox {
    let action: (Int, UInt32, UInt32, String) -> Void
    init(_ action: @escaping (Int, UInt32, UInt32, String) -> Void) { self.action = action }
}

private let releaseTriggerCaptureBox: gesto_release = { context in
    if let context { Unmanaged<TriggerCaptureBox>.fromOpaque(context).release() }
}

private let triggerCaptureCallback: gesto_trigger_cb = { context, kind, code, modifiers, label in
    guard let context else { return }
    let box = Unmanaged<TriggerCaptureBox>.fromOpaque(context).takeUnretainedValue()
    let text = label.map { String(cString: $0) } ?? ""
    box.action(Int(kind), code, modifiers, text)
}

/// The "Auslöser" section of the general pane (issue #282): a dropdown with the presets and the custom entry, the
/// summary and the warnings of the chosen trigger, and the recorder for a custom trigger. The recorder listens in
/// the capture phase on the pane, so it sees the next button, key or modifier set while the settings are open.
final class TriggerSection {
    let root: Widget
    private let controller: SettingsController
    private let surface: Widget
    private let dropdown: Widget
    private let recordButton: Widget
    private let summaryLabel: Widget
    private let hintLabel: Widget
    private let warningsLabel: Widget
    private let session: LinuxSession
    private let waylandHint: Widget
    private var gnomeState: GnomeExtensionState?
    private var recorder = TriggerRecorder()
    /// The capture token while recording, `nil` otherwise.
    private var capture: UnsafeMutableRawPointer?
    /// `true` once a recording ended and its capture is still to be released after the current event.
    private var isEnding = false
    /// Set while the widgets are updated from the settings, so their signals do not write back.
    private var isApplying = false

    init(controller: SettingsController, surface: Widget, environment: [String: String]) {
        self.controller = controller
        self.surface = surface
        root = gesto_box_new(1, 6)
        gesto_box_append(root, heading(Localization.text(de: "Auslöser", en: "Trigger")))
        dropdown = Self.makeDropdown()
        gesto_box_append(root, settingsRow(Localization.text(de: "Auslöser", en: "Trigger"), control: dropdown))
        summaryLabel = gesto_label_new("")!
        gesto_label_set_wrap(summaryLabel, 1)
        gesto_box_append(root, summaryLabel)
        recordButton = gesto_button_new(GeneralPaneTitles.recordLabel)!
        gesto_box_append(root, settingsRow(Localization.text(de: "Eigener Auslöser", en: "Custom Trigger"), control: recordButton))
        hintLabel = gesto_label_new("")!
        gesto_label_set_wrap(hintLabel, 1)
        gesto_widget_add_class(hintLabel, "dim-label")
        gesto_box_append(root, hintLabel)
        warningsLabel = gesto_label_new("")!
        gesto_label_set_wrap(warningsLabel, 1)
        gesto_box_append(root, warningsLabel)
        session = LinuxSession(environment: environment)
        waylandHint = hint(LinuxTriggerPresentation.waylandHint)
        gesto_box_append(root, waylandHint)
        gnomeStateChanged(nil)

        onDropdownSelected(dropdown) { [unowned self] index in self.dropdownChanged(index) }
        onClicked(recordButton) { [unowned self] in self.toggleRecording() }
        controller.onChange { [unowned self] settings in self.apply(settings) }
        apply(controller.settings)
    }

    /// Shows or hides the hint that only mouse buttons work, or the note on the trigger under Wayland.
    func gnomeStateChanged(_ state: GnomeExtensionState?) {
        gnomeState = state
        showWaylandNote(for: controller.settings.gestureTrigger)
    }

    private func showWaylandNote(for trigger: GestureTrigger) {
        let note = GnomeSectionModel.triggerNote(session: session, state: gnomeState, trigger: trigger)
        gesto_label_set_text(waylandHint, note ?? "")
        gesto_widget_set_visible(waylandHint, note == nil ? 0 : 1)
    }

    /// The dropdown texts: the presets, then the custom entry. The strings are copied by GTK, so they are freed here.
    private static func makeDropdown() -> Widget {
        let copies: [UnsafeMutablePointer<CChar>?] = TriggerPaneModel.dropdownItems().map { strdup($0) }
        defer { copies.forEach { free($0) } }
        let pointers: [UnsafePointer<CChar>?] = copies.map { $0.map { UnsafePointer($0) } }
        return gesto_dropdown_new(pointers, Int32(pointers.count))!
    }

    /// Shows the trigger in use: the dropdown entry, the summary, the warnings, and the recorder button for a custom one.
    private func apply(_ settings: GestoSettings) {
        isApplying = true
        defer { isApplying = false }
        let trigger = settings.gestureTrigger
        let index = capture != nil ? TriggerPaneModel.customIndex : TriggerPaneModel.selectedIndex(for: trigger)
        gesto_dropdown_set_selected(dropdown, Int32(index))
        gesto_label_set_text(summaryLabel, TriggerPaneModel.summary(trigger))
        gesto_label_set_text(warningsLabel, TriggerPaneModel.warnings(trigger, session: session).joined(separator: "\n"))
        showWaylandNote(for: trigger)
        gesto_widget_set_visible(recordButton, index == TriggerPaneModel.customIndex ? 1 : 0)
        gesto_widget_set_visible(hintLabel, capture != nil ? 1 : 0)
    }

    private func dropdownChanged(_ index: Int) {
        guard !isApplying else { return }
        if let preset = TriggerPaneModel.preset(at: index) {
            stopRecording(hint: nil)
            controller.change { $0.setGestureTrigger(preset) }
        } else {
            startRecording()
        }
    }

    private func toggleRecording() {
        if capture != nil {
            stopRecording(hint: nil)
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        guard capture == nil else { return }
        recorder = TriggerRecorder()
        isEnding = false
        let context = Unmanaged.passRetained(TriggerCaptureBox { [unowned self] kind, code, modifiers, label in
            self.captured(kind: kind, code: code, modifiers: modifiers, label: label)
        }).toOpaque()
        capture = gesto_trigger_capture_start(surface, triggerCaptureCallback, context, releaseTriggerCaptureBox)
        gesto_button_set_label(recordButton, GeneralPaneTitles.cancelLabel)
        gesto_label_set_text(hintLabel, LinuxTriggerPresentation.recordingPrompt)
        gesto_widget_set_visible(hintLabel, 1)
        gesto_dropdown_set_selected(dropdown, Int32(TriggerPaneModel.customIndex))
    }

    /// Ends the recording and releases its capture. `hint` is shown in place of the prompt (a refused press).
    private func stopRecording(hint: String?) {
        if let capture {
            gesto_trigger_capture_stop(capture)
        }
        capture = nil
        isEnding = false
        gesto_button_set_label(recordButton, GeneralPaneTitles.recordLabel)
        gesto_label_set_text(hintLabel, hint ?? "")
        gesto_widget_set_visible(hintLabel, hint == nil ? 0 : 1)
    }

    /// One raw input of the recorder: a button, a key or a modifier change. The recorder decides what it means.
    private func captured(kind: Int, code: UInt32, modifiers: UInt32, label: String) {
        guard capture != nil, !isEnding else { return }
        guard let input = LinuxTriggerMapping.recorderInput(kind: Int32(kind), code: code, modifiers: modifiers, label: label) else {
            return
        }
        switch recorder.handle(input) {
        case .recording:
            return
        case .recorded(let trigger):
            end(hint: nil) { $0.setGestureTrigger(trigger) }
        case .rejected(let rejection):
            end(hint: LinuxTriggerPresentation.message(rejection), change: nil)
        case .cancelled:
            end(hint: nil, change: nil)
        }
    }

    /// Stops the recording after the current event: the capture's callback must not release its own context.
    private func end(hint: String?, change: ((inout GestoSettings) -> Void)?) {
        isEnding = true
        afterCurrentEvent { [unowned self] in
            self.stopRecording(hint: hint)
            if let change { self.controller.change(change) }
        }
    }
}

/// Button texts of the recorder; kept apart so the general pane can show the same words.
enum GeneralPaneTitles {
    static var recordLabel: String { Localization.text(de: "Aufnehmen", en: "Record") }
    static var cancelLabel: String { Localization.text(de: "Abbrechen", en: "Cancel") }
}
#endif
