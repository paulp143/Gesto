#if os(Linux)
import CGestoGtk
import GestoCore
import GestoLinuxKit

/// The question before a downloaded update replaces Gesto (issue #208): the texts are those of the macOS app. The
/// dialog is modal on the settings window. "Installieren und neu starten" confirms; "Abbrechen" and closing the
/// window cancel, so an update is never installed by closing the dialog.
final class ConfirmationDialog {
    private let window: Widget
    private let cancel: () -> Void
    private let finished: () -> Void
    /// Set when a button decided, so the window's destruction afterwards does not cancel a second time.
    private var isDecided = false

    init(parent: Widget, version: String, confirm: @escaping () -> Void, cancel: @escaping () -> Void, finished: @escaping () -> Void) {
        self.cancel = cancel
        self.finished = finished
        window = gesto_dialog_window_new(parent, LinuxUpdatePaneModel.confirmTitle(version: version), 420, 160)

        let content = gesto_box_new(1, 12)!
        gesto_widget_set_margins(content, 16)
        gesto_box_append(content, heading(LinuxUpdatePaneModel.confirmTitle(version: version)))
        let message = gesto_label_new(LinuxUpdatePaneModel.confirmMessage)!
        gesto_label_set_wrap(message, 1)
        gesto_box_append(content, message)

        let actions = gesto_box_new(0, 6)!
        let cancelButton = gesto_button_new(LinuxUpdatePaneModel.cancelTitle)!
        let confirmButton = gesto_button_new(LinuxUpdatePaneModel.confirmButton)!
        onClicked(cancelButton) { [self] in decide(confirmed: false, confirm: confirm) }
        onClicked(confirmButton) { [self] in decide(confirmed: true, confirm: confirm) }
        gesto_box_append(actions, cancelButton)
        gesto_box_append(actions, confirmButton)
        gesto_box_append(content, actions)
        gesto_window_set_child(window, content)

        // The window's destruction covers every way the dialog ends. The handler keeps this object alive until then.
        let context = Unmanaged.passRetained(Destroyed { [self] in decide(confirmed: false, confirm: confirm) }).toOpaque()
        gesto_signal_connect(window, "destroy", { context in
            guard let context else { return }
            Unmanaged<Destroyed>.fromOpaque(context).takeUnretainedValue().action()
        }, context, { context in
            if let context { Unmanaged<Destroyed>.fromOpaque(context).release() }
        })
        gesto_window_present(window)
    }

    /// Closes the dialog without a decision: the update no longer waits for one (cancelled elsewhere, or the setting
    /// was switched off). Neither button's action runs.
    func dismiss() {
        guard !isDecided else { return }
        isDecided = true
        gesto_window_close(window)
    }

    private final class Destroyed {
        let action: () -> Void
        init(_ action: @escaping () -> Void) { self.action = action }
    }

    /// The first decision counts: a button, or the destruction of the window as a cancel.
    private func decide(confirmed: Bool, confirm: () -> Void) {
        guard !isDecided else { return }
        isDecided = true
        if confirmed { confirm() } else { cancel() }
        finished()
        gesto_window_close(window)
    }
}
#endif
