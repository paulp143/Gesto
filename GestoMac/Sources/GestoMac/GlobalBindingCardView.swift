import GestoCore
import SwiftUI

/// One gesture card of the grid (issue #95). Layout only; data and actions come from `GlobalBindingsSettingsModel`.
struct GlobalBindingCardView: View {
    let card: GlobalBindingsSettingsModel.Card
    let model: GlobalBindingsSettingsModel
    @Bindable var settings: SettingsModel
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    @State private var isPresentingNewShortcut = false

    static let minimumWidth: CGFloat = 180

    private var row: GlobalBindingsSettingsModel.Row { card.row }
    private var isRecordingThisCard: Bool { model.recordingTarget == .row(row.gesture) }

    private var rowHint: GlobalBindingsSettingsModel.Hint? {
        guard let hint = model.hint, hint.target == .row(row.gesture) else { return nil }
        return hint
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(card.gestureSymbols)
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    .accessibilityHidden(true)
                Spacer()
                cornerButton
            }
            Text(card.gestureName)
                .font(.body.weight(.medium))
                .foregroundStyle(row.state == .removed ? .secondary : .primary)
            if row.state == .removed {
                removedContent
            } else {
                activeContent
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(.quinary, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(nsColor: .separatorColor)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(card.accessibilityLabel)
        .onChange(of: isPaneActive) { _, active in
            if !active {
                isPresentingNewShortcut = false
            }
        }
    }

    /// ↺ for a changed or removed default gesture, ✕ otherwise.
    private var cornerButton: some View {
        let isReset = card.cornerAction == .resetToDefault
        return Button {
            model.performCornerAction(card.cornerAction, for: row.gesture)
        } label: {
            Image(systemName: isReset ? SettingsResetButton.systemImage : "xmark")
        }
        .buttonStyle(.borderless)
        .help(isReset ? SettingsResetButton.helpText : "Geste entfernen")
        .accessibilityLabel(
            isReset
                ? GlobalBindingsSettingsModel.resetCardAccessibilityLabel(gestureName: card.gestureName)
                : GlobalBindingsSettingsModel.removeCardAccessibilityLabel(gestureName: card.gestureName)
        )
        .disabled(model.isRecording)
    }

    private var removedContent: some View {
        Text(row.caption ?? "")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var activeContent: some View {
        if isRecordingThisCard {
            Button(GlobalBindingsSettingsModel.cancelButton) {
                model.toggleRecording(for: .row(row.gesture))
            }
            .controlSize(.small)
            .keyboardShortcut(.cancelAction)
            Text(GlobalBindingsSettingsModel.recordingHint)
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if let menuSelection = card.menuSelection {
            actionMenu(selection: menuSelection)
        }
        if let caption = row.caption {
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        if let shortcut = row.shortcutText {
            Text(shortcut)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        if let rowHint {
            Text(rowHint.text)
                .font(.caption)
                .foregroundStyle(rowHint.isError ? .red : .secondary)
        }
    }

    private func actionMenu(selection: GlobalBindingsSettingsModel.ActionMenuItem) -> some View {
        Menu {
            Picker(selection: Binding(
                get: { selection },
                set: { model.selectMenuItem($0, for: row.gesture) }
            )) {
                ForEach(model.choiceGroups) { group in
                    Section(group.title) {
                        ForEach(group.choices) { choice in
                            Text(choice.title).tag(GlobalBindingsSettingsModel.ActionMenuItem.action(choice.reference))
                        }
                    }
                }
                if row.state == .missingShortcut, let ref = row.reference {
                    Text(ActionPresentation.missingShortcutTitle)
                        .tag(GlobalBindingsSettingsModel.ActionMenuItem.action(ref))
                }
                if case .activateApp? = row.reference, let ref = row.reference {
                    Text(row.actionTitle).tag(GlobalBindingsSettingsModel.ActionMenuItem.action(ref))
                }
                if row.switchableAction != nil {
                    Section {
                        Text(GlobalBindingsSettingsModel.disabledMenuTitle)
                            .tag(GlobalBindingsSettingsModel.ActionMenuItem.disabled)
                    }
                }
            } label: {
                EmptyView()
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button(GlobalBindingsSettingsModel.activateAppMenuTitle) {
                model.pickAppToActivate(for: row.gesture)
            }
            Button(GlobalBindingsSettingsModel.newUserShortcutTitle) {
                isPresentingNewShortcut = true
            }
            if row.isRecordable {
                Button(GlobalBindingsSettingsModel.reRecordMenuTitle) {
                    model.toggleRecording(for: .row(row.gesture))
                }
            }
        } label: {
            Text(card.menuTitle)
        }
        .fixedSize()
        .disabled(model.isRecording)
        .sheet(isPresented: $isPresentingNewShortcut) {
            NewUserShortcutSheet(gesture: row.gesture, listModel: model, settings: settings)
        }
    }
}

/// Dashed "+ Neue Geste" card at the end of the grid; replaces the former "Neue Geste" row (issue #95).
struct NewBindingCardView: View {
    @Bindable var model: GlobalBindingsSettingsModel

    private var isRecordingNewBinding: Bool { model.recordingTarget == .newBinding }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(GlobalBindingsSettingsModel.newCardTitle, systemImage: GlobalBindingsSettingsModel.newCardSymbol)
                .font(.body.weight(.medium))

            Menu(model.newBindingTitle) {
                Picker(selection: $model.newBindingAction) {
                    ForEach(model.choiceGroups) { group in
                        Section(group.title) {
                            ForEach(group.choices) { choice in
                                Text(choice.title).tag(choice.reference)
                            }
                        }
                    }
                    if case .activateApp = model.newBindingAction {
                        Text(model.newBindingTitle).tag(model.newBindingAction)
                    }
                } label: {
                    EmptyView()
                }
                .pickerStyle(.inline)
                .labelsHidden()
                Divider()
                Button(GlobalBindingsSettingsModel.activateAppMenuTitle) {
                    model.pickAppForNewBinding()
                }
            }
            .fixedSize()
            .disabled(model.isRecording)

            if isRecordingNewBinding {
                Button(GlobalBindingsSettingsModel.cancelButton) {
                    model.toggleRecording()
                }
                .controlSize(.small)
                .keyboardShortcut(.cancelAction)
                Text(GlobalBindingsSettingsModel.recordingHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button(GlobalBindingsSettingsModel.recordButton) {
                    model.toggleRecording()
                }
                .controlSize(.small)
                .disabled(model.isRecording)
                if let hint = model.hint, hint.target == .newBinding {
                    Text(hint.text)
                        .font(.caption)
                        .foregroundStyle(hint.isError ? .red : .secondary)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
    }
}
