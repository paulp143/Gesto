import GestoCore
import SwiftUI

struct GlobalBindingsSection: View {
    let model: GlobalBindingsSettingsModel
    @Bindable var settings: SettingsModel
    @State private var showingResetAllConfirmation = false

    var body: some View {
        Section {
            ForEach(model.rows) { row in
                BindingRowView(row: row, model: model, settings: settings)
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
                    isPresented: $showingResetAllConfirmation
                ) {
                    Button(GlobalBindingsSettingsModel.resetAllConfirmButton, role: .destructive) {
                        model.resetAll()
                    }
                } message: {
                    Text(GlobalBindingsSettingsModel.resetAllConfirmMessage)
                }
            }
        }
        .bindingDuplicateConfirmation(model: model, userShortcuts: settings.userShortcuts)
    }
}

private struct NewBindingRowView: View {
    @Bindable var model: GlobalBindingsSettingsModel

    private var isRecordingNewBinding: Bool { model.recordingTarget == .newBinding }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text(GlobalBindingsSettingsModel.addLabel)

                Picker(selection: $model.newBindingAction) {
                    ForEach(model.choiceGroups) { group in
                        Section(group.title) {
                            ForEach(group.choices) { choice in
                                Text(choice.title).tag(choice.reference)
                            }
                        }
                    }
                } label: {
                    EmptyView()
                }
                .pickerStyle(.menu)
                .labelsHidden()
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
