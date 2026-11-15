import GestoCore
import Observation
import SwiftUI

/// What a binding row and its duplicate dialog need from their list model: the "Global" list
/// (issue #72) and the app profiles (issue #73). Main-actor isolated like the models.
@MainActor
protocol BindingListModel: AnyObject, Observable {
    var recordingTarget: GlobalBindingsSettingsModel.Hint.Target? { get }
    var isRecording: Bool { get }
    var hint: GlobalBindingsSettingsModel.Hint? { get }
    var pendingDuplicate: GlobalBindingsSettingsModel.PendingDuplicate? { get }
    var choiceGroups: [GlobalBindingsSettingsModel.ChoiceGroup] { get }
    func setAction(_ reference: ActionReference, for gesture: GestoGesture)
    func removeBinding(for gesture: GestoGesture)
    func resetBinding(for gesture: GestoGesture)
    func activateTemplate(for gesture: GestoGesture)
    func pickAppToActivate(for gesture: GestoGesture)
    func toggleRecording(for target: GlobalBindingsSettingsModel.Hint.Target)
    func confirmDuplicate()
    func cancelDuplicate()
}

extension BindingListModel {
    func activateTemplate(for gesture: GestoGesture) {}
}

extension GlobalBindingsSettingsModel: BindingListModel {}

struct BindingRowView<Model: BindingListModel>: View {
    let row: GlobalBindingsSettingsModel.Row
    let model: Model
    @Bindable var settings: SettingsModel
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    /// Shows the sheet that records a new shortcut for this gesture (issue #75).
    @State private var isPresentingNewShortcut = false

    private var isRecordingThisRow: Bool { model.recordingTarget == .row(row.gesture) }

    var body: some View {
        if row.state == .removed || row.state == .template {
            removedRowView
                .onChange(of: isPaneActive) { _, active in
                    if !active {
                        isPresentingNewShortcut = false
                    }
                }
        } else {
            activeRowView
                .onChange(of: isPaneActive) { _, active in
                    if !active {
                        isPresentingNewShortcut = false
                    }
                }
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

                Button(row.state == .template ? GlobalBindingsSettingsModel.activateTemplateButton : GlobalBindingsSettingsModel.restoreButton) {
                    if row.state == .template {
                        model.activateTemplate(for: row.gesture)
                    } else {
                        model.resetBinding(for: row.gesture)
                    }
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

                Menu {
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
                        if case .activateApp? = row.reference, let ref = row.reference {
                            Text(row.actionTitle).tag(ref)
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
                } label: {
                    Text(row.actionTitle)
                }
                .fixedSize()
                .disabled(model.isRecording)
                .sheet(isPresented: $isPresentingNewShortcut) {
                    NewUserShortcutSheet(gesture: row.gesture, listModel: model, settings: settings)
                }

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
                        .fixedSize()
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

extension View {
    /// The "Zusätzlich belegen" confirmation for an action that already has a gesture (issue #72),
    /// shared by the global list and the app profiles (issue #73).
    func bindingDuplicateConfirmation<Model: BindingListModel>(
        model: Model,
        userShortcuts: [UserShortcut],
        isActive: Bool = true
    ) -> some View {
        confirmationDialog(
            model.pendingDuplicate.map {
                GlobalBindingsSettingsModel.duplicateTitle(
                    actionTitle: ActionPresentation.title(for: $0.reference, userShortcuts: userShortcuts)
                )
            } ?? "",
            isPresented: Binding(
                get: { isActive && model.pendingDuplicate != nil },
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
