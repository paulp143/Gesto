import GestoCore
import SwiftUI

struct GlobalBindingsSection: View {
    let model: GlobalBindingsSettingsModel
    @Bindable var settings: SettingsModel
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    @State private var showingResetAllConfirmation = false

    var body: some View {
        let rows = model.rows
        let quitAnchor = rows.first { $0.reference == .builtIn(.quitApp) }?.gesture
        Section {
            ForEach(rows) { row in
                BindingRowView(row: row, model: model, settings: settings)
                // Directly under the row of "App beenden" (issue #77).
                if row.gesture == quitAnchor {
                    QuitConfirmationRowView(model: model)
                }
            }
            if quitAnchor == nil {
                QuitConfirmationRowView(model: model)
            }
            NewBindingRowView(model: model)
        } header: {
            Text(GlobalBindingsSettingsModel.title)
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text(GlobalBindingsSettingsModel.footer)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button(GlobalBindingsSettingsModel.resetAllButton) {
                    showingResetAllConfirmation = true
                }
                .disabled(!model.hasChanges || model.isRecording)
                .confirmationDialog(
                    GlobalBindingsSettingsModel.resetAllConfirmTitle,
                    isPresented: Binding(
                        get: { isPaneActive && showingResetAllConfirmation },
                        set: { showingResetAllConfirmation = $0 }
                    )
                ) {
                    Button(GlobalBindingsSettingsModel.resetAllConfirmButton, role: .destructive) {
                        model.resetAll()
                    }
                } message: {
                    Text(GlobalBindingsSettingsModel.resetAllConfirmMessage)
                }
            }
        }
        .bindingDuplicateConfirmation(model: model, userShortcuts: settings.userShortcuts, isActive: isPaneActive)
        .onChange(of: isPaneActive) { _, active in
            if !active {
                showingResetAllConfirmation = false
            }
        }
    }
}

/// "Bestätigungsgeste" (issue #77): switch, gesture badge and "Neu aufnehmen". Layout only; the
/// state lives in `GlobalBindingsSettingsModel`.
private struct QuitConfirmationRowView: View {
    let model: GlobalBindingsSettingsModel

    var body: some View {
        let row = model.quitConfirmationRow
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Toggle(isOn: Binding(
                    get: { model.quitConfirmationRow.isEnabled },
                    set: { model.setQuitConfirmationEnabled($0) }
                )) {
                    Text(GlobalBindingsSettingsModel.quitConfirmationTitle)
                }
                .disabled(model.isRecording)
                Text(row.gestureText)
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 36)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    .accessibilityLabel(row.accessibilityLabel)
                Spacer()
                if model.isRecordingQuitConfirmation {
                    Button(GlobalBindingsSettingsModel.cancelButton) {
                        model.toggleQuitConfirmationRecording()
                    }
                    .keyboardShortcut(.cancelAction)
                } else {
                    Button(GlobalBindingsSettingsModel.quitConfirmationRecordButton) {
                        model.toggleQuitConfirmationRecording()
                    }
                    .disabled(!row.isEnabled || model.isRecording)
                }
            }
            if model.isRecordingQuitConfirmation {
                Text(GlobalBindingsSettingsModel.recordingHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if let hint = model.quitConfirmationHint {
                Text(hint.text)
                    .font(.callout)
                    .foregroundStyle(hint.isError ? .red : .secondary)
            } else {
                Text(GlobalBindingsSettingsModel.quitConfirmationCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct NewBindingRowView: View {
    @Bindable var model: GlobalBindingsSettingsModel

    private var isRecordingNewBinding: Bool { model.recordingTarget == .newBinding }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text(GlobalBindingsSettingsModel.addLabel)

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

                Spacer()

                if isRecordingNewBinding {
                    Button(GlobalBindingsSettingsModel.cancelButton) {
                        model.toggleRecording()
                    }
                    .keyboardShortcut(.cancelAction)
                } else {
                    Button(GlobalBindingsSettingsModel.recordButton) {
                        model.toggleRecording()
                    }
                    .disabled(model.isRecording && !isRecordingNewBinding)
                }
            }

            if isRecordingNewBinding {
                Text(GlobalBindingsSettingsModel.recordingHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let hint = model.hint, hint.target == .newBinding {
                Text(hint.text)
                    .font(.caption)
                    .foregroundStyle(hint.isError ? .red : .secondary)
            }
        }
    }
}
