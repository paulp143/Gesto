import GestoCore
import SwiftUI

/// The dialog that creates a gesture. Layout only; state and rules live in `NewGestureModel`.
struct NewGestureSheet: View {
    static let width: CGFloat = 420
    private static let padding: CGFloat = 20
    private static let actionSpacing: CGFloat = 8
    /// Both ways to an action get half of the row.
    private static let actionWidth = (width - 2 * padding - actionSpacing) / 2
    static var drawingHint: String {
        Localization.text(de: "Hier mit gedrückter Maustaste zeichnen", en: "Hold a mouse button and draw here")
    }
    static var removeLastTitle: String { Localization.text(de: "Letzte entfernen", en: "Remove Last") }

    let model: NewGestureModel
    @Bindable var settings: SettingsModel
    let presence: GestureDialogPresence
    @FocusState private var isNameFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            gestureInput
            actionInput
            remarks
            buttons
        }
        .padding(Self.padding)
        .frame(width: Self.width)
        .onDisappear { model.end() }
    }

    /// Title and gesture share a row, so the dialog fits the settings window with every message.
    private var header: some View {
        let gesture = model.displayedGesture
        return HStack(alignment: .firstTextBaseline) {
            Text(GlobalBindingsSettingsModel.newCardTitle)
                .font(.headline)
            Spacer()
            Text(gesture.isEmpty ? GesturePresentation.emptyGestureName : gesture.description)
                .font(.title3.weight(.semibold))
                .foregroundStyle(gesture.isEmpty ? .secondary : .primary)
                .accessibilityLabel(GesturePresentation.accessibilityLabel(for: gesture))
        }
    }

    @ViewBuilder
    private var gestureInput: some View {
        StrokeDrawingArea(
            presence: presence,
            lineWidth: CGFloat(settings.trailWidth),
            color: TrailColorConversion.cgColor(settings.trailColor),
            hint: model.showsDrawingHint ? Self.drawingHint : nil
        ) { phase, x, y in
            model.draw(phase, x: x, y: y)
        }
        .frame(width: StrokeDrawingArea.size.width, height: StrokeDrawingArea.size.height)
        HStack(spacing: 6) {
            ForEach([Direction.left, .up, .down, .right], id: \.self) { direction in
                Button(Gesture(direction).description) {
                    model.append(direction)
                }
                .accessibilityLabel(GesturePresentation.name(for: direction))
            }
            Spacer()
            Button(Self.removeLastTitle) {
                model.removeLast()
            }
            .disabled(model.gesture.isEmpty)
        }
        message(model.gestureMessage)
    }

    @ViewBuilder
    private var actionInput: some View {
        HStack(spacing: Self.actionSpacing) {
            actionPicker
                .frame(width: Self.actionWidth)
            recordButton
                .frame(width: Self.actionWidth)
        }
        if model.recordedKeysText != nil {
            nameField
        }
        message(model.actionMessage)
        message(model.nameMessage)
    }

    private var actionPicker: some View {
        ActionPickerButton(
            title: selectedTitle ?? AppProfilesSettingsModel.chooseActionButton,
            sections: {
                var current: ActionPickerCurrent?
                if case .existing(let reference) = model.action, case .activateApp = reference,
                   let title = model.actionTitle {
                    current = ActionPickerCurrent(reference: reference, title: title)
                }
                return ActionPickerLayout.sections(groups: model.choiceGroups, selection: selection, current: current)
            },
            footerActions: [
                ActionPickerFooterAction(title: GlobalBindingsSettingsModel.activateAppMenuTitle) {
                    model.pickApp()
                },
            ],
            onSelect: { item in
                if case .action(let reference) = item { model.choose(reference) }
            }
        )
        // The key monitor of a recording would swallow the keys typed in the popover.
        .disabled(model.isRecording)
    }

    private var recordButton: some View {
        Button {
            model.toggleRecording()
        } label: {
            Text(recordTitle)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private var nameField: some View {
        HStack(spacing: Self.actionSpacing) {
            Text(UserShortcutsSettingsModel.namePlaceholder)
                // The field carries the label itself.
                .accessibilityHidden(true)
            TextField(UserShortcutsSettingsModel.namePlaceholder, text: Bindable(model).shortcutTitle,
                      prompt: model.suggestedTitle.map { Text($0) })
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .focused($isNameFocused)
                .onChange(of: isNameFocused) { _, focused in
                    // A recording swallows every key; a focused name field must receive typing.
                    if focused { model.stopRecording() }
                }
        }
    }

    /// The chosen existing action; `nil` while a recorded shortcut or nothing is chosen.
    private var selectedTitle: String? {
        if case .existing = model.action { model.actionTitle } else { nil }
    }

    private var recordTitle: String {
        if model.isRecording {
            return UserShortcutsSettingsModel.recordingTitle
        }
        return model.recordedKeysText ?? UserShortcutsSettingsModel.recordTitle
    }

    private var selection: GlobalBindingsSettingsModel.ActionMenuItem? {
        guard case .existing(let reference) = model.action else { return nil }
        return .action(reference)
    }

    @ViewBuilder
    private var remarks: some View {
        if let conflict = model.conflict {
            HStack(alignment: .firstTextBaseline) {
                Text(NewGestureModel.conflictText(gesture: model.gesture.description, title: conflict.title))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Toggle(NewGestureModel.replaceTitle, isOn: Bindable(model).isReplacing)
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
            .font(.callout)
        }
        if let locked = model.lockedMessage {
            message(.init(text: locked, isError: true))
        }
        ForEach(model.notes, id: \.self) { note in
            message(.init(text: note, isError: false))
        }
    }

    @ViewBuilder
    private func message(_ message: NewGestureModel.Message?) -> some View {
        if let message {
            Text(message.text)
                .font(.callout)
                .foregroundStyle(message.isError ? Color.red : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var buttons: some View {
        HStack {
            Spacer()
            Button(GlobalBindingsSettingsModel.cancelButton, role: .cancel) {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            Button(SearchMenuSettingsModel.saveTitle) {
                if model.save() {
                    dismiss()
                }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!model.canSave)
        }
    }
}
