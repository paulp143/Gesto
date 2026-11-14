import GestoCore
import SwiftUI

struct GlobalBindingsSection: View {
    let model: GlobalBindingsSettingsModel
    @Bindable var settings: SettingsModel
    @State private var showingResetAllConfirmation = false

    var body: some View {
        Section {
            ForEach(model.rows) { row in
                GlobalBindingRowView(row: row, model: model, settings: settings)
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
        .confirmationDialog(
            model.pendingDuplicate.map {
                GlobalBindingsSettingsModel.duplicateTitle(
                    actionTitle: ActionPresentation.title(for: $0.reference, userShortcuts: settings.userShortcuts)
                )
            } ?? "",
            isPresented: Binding(
                get: { model.pendingDuplicate != nil },
                set: { if !$0 { model.cancelDuplicate() } }
            ),
            presenting: model.pendingDuplicate
        ) { _ in
            Button(GlobalBindingsSettingsModel.duplicateConfirmButton) {
                model.confirmDuplicate()
            }
            Button(GlobalBindingsSettingsModel.cancelButton, role: .cancel) {
                model.cancelDuplicate()
            }
        } message: { p in
            Text(GlobalBindingsSettingsModel.duplicateMessage(
                gesture: p.gesture.description,
                otherGestures: p.otherGestures.map(\.description).joined(separator: ", ")
            ))
        }
    }
}

private struct GlobalBindingRowView: View {
    let row: GlobalBindingsSettingsModel.Row
    let model: GlobalBindingsSettingsModel
    @Bindable var settings: SettingsModel

    private var isRecordingThisRow: Bool { model.recordingTarget == .row(row.gesture) }

    var body: some View {
        if row.state == .removed {
            removedRowView
        } else {
            activeRowView
        }
    }

    private var removedRowView: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text(row.gesture.description)
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 36)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                Text(row.caption ?? "")
                    .foregroundStyle(.secondary)

                Spacer()

                Button(GlobalBindingsSettingsModel.restoreButton) {
                    model.resetBinding(for: row.gesture)
                }
                .disabled(model.isRecording)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(row.accessibilityLabel)

            if let hint = model.hint, hint.target == .row(row.gesture) {
                Text(hint.text)
                    .font(.caption)
                    .foregroundStyle(hint.isError ? .red : .secondary)
            }
        }
    }

    private var activeRowView: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text(row.gesture.description)
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 36)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    .accessibilityHidden(true)

                Picker(
                    selection: Binding(
                        get: { row.reference ?? .builtIn(.back) },
                        set: { model.setAction($0, for: row.gesture) }
                    )
                ) {
                    ForEach(model.choiceGroups) { group in
                        Section(group.title) {
                            ForEach(group.choices) { choice in
                                Text(choice.title).tag(choice.reference)
                            }
                        }
                    }
                    if row.state == .missingShortcut, let ref = row.reference {
                        Text(ActionPresentation.missingShortcutTitle).tag(ref)
                    }
                } label: {
                    EmptyView()
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                .disabled(model.isRecording)

                if let caption = row.caption {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if let shortcutText = row.shortcutText {
                    Text(shortcutText)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                if row.isRecordable {
                    if isRecordingThisRow {
                        Button(GlobalBindingsSettingsModel.cancelButton) {
                            model.toggleRecording(for: .row(row.gesture))
                        }
                        .controlSize(.small)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityLabel(GlobalBindingsSettingsModel.cancelRecordingAccessibilityLabel)
                    } else {
                        Button(GlobalBindingsSettingsModel.recordButton) {
                            model.toggleRecording(for: .row(row.gesture))
                        }
                        .controlSize(.small)
                        .disabled(model.isRecording)
                        .accessibilityLabel(GlobalBindingsSettingsModel.recordAccessibilityLabel(gesture: row.gesture))
                    }
                }

                if let action = row.switchableAction {
                    Toggle("", isOn: $settings[isActionEnabled: action])
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .disabled(model.isRecording)
                }

                Menu {
                    Button(GlobalBindingsSettingsModel.removeButton) {
                        model.removeBinding(for: row.gesture)
                    }
                    if row.canResetToDefault {
                        Button(GlobalBindingsSettingsModel.resetButton) {
                            model.resetBinding(for: row.gesture)
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(model.isRecording)
                .accessibilityLabel(GlobalBindingsSettingsModel.moreButton)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(row.accessibilityLabel)

            if isRecordingThisRow {
                Text(GlobalBindingsSettingsModel.recordingHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if let hint = model.hint, hint.target == .row(row.gesture) {
                Text(hint.text)
                    .font(.caption)
                    .foregroundStyle(hint.isError ? .red : .secondary)
            }
        }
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
