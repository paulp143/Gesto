import GestoCore
import SwiftUI

/// "Eigene Tastenkürzel" (issue #75): create, rename, re-record and delete user shortcuts.
/// Layout only; state lives in `UserShortcutsSettingsModel`. No animation, no timers.
struct UserShortcutsSection: View {
    let model: UserShortcutsSettingsModel
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    @FocusState private var isDraftFocused: Bool

    var body: some View {
        Section {
            if model.rows.isEmpty {
                Text(UserShortcutsSettingsModel.emptyText)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(model.rows) { row in
                    UserShortcutRowView(row: row, model: model)
                }
            }
            draftRow
        } header: {
            SettingsSectionHeader(title: UserShortcutsSettingsModel.sectionTitle, systemImage: "keyboard")
        } footer: {
            Text(UserShortcutsSettingsModel.footer)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .confirmationDialog(
            model.pendingDeletion.map { UserShortcutsSettingsModel.deletionTitle($0.title) } ?? "",
            isPresented: Binding(
                get: { isPaneActive && model.pendingDeletion != nil },
                set: { if !$0 { model.cancelDelete() } }
            ),
            titleVisibility: .visible,
            presenting: model.pendingDeletion
        ) { _ in
            Button(UserShortcutsSettingsModel.deleteTitle, role: .destructive) {
                model.confirmDelete()
            }
            Button(UserShortcutsSettingsModel.cancelTitle, role: .cancel) {
                model.cancelDelete()
            }
        } message: { pending in
            Text(UserShortcutsSettingsModel.deletionMessage(pending))
        }
        .onChange(of: isPaneActive) { _, active in
            if !active {
                isDraftFocused = false
            }
        }
    }

    /// New shortcut: name field, key recorder and the add button.
    private var draftRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                TextField(UserShortcutsSettingsModel.namePlaceholder, text: Bindable(model).draftTitle)
                    .focused($isDraftFocused)
                    .onSubmit { model.addDraft() }
                    .onChange(of: isDraftFocused) { _, focused in
                        // A recording swallows every key; a focused name field must receive typing.
                        if focused { model.cancelRecording() }
                    }
                recordButton(target: .draft, text: model.draftKeysText)
                Button(UserShortcutsSettingsModel.addTitle) {
                    model.addDraft()
                }
                .disabled(!model.canAddDraft)
            }
            hintText(for: .draft)
        }
    }

    private func recordButton(target: UserShortcutsSettingsModel.Target, text: String?) -> some View {
        let title: String
        if model.recordingTarget == target {
            title = UserShortcutsSettingsModel.recordingTitle
        } else {
            title = text ?? UserShortcutsSettingsModel.recordTitle
        }
        return Button(title) {
            model.toggleRecording(for: target)
        }
        .disabled(model.isRecording && model.recordingTarget != target)
    }

    @ViewBuilder
    private func hintText(for target: UserShortcutsSettingsModel.Target) -> some View {
        if let hint = model.hint, hint.target == target {
            Text(hint.text)
                .font(.callout)
                .foregroundStyle(hint.isError ? Color.red : Color.secondary)
        }
    }
}

/// One shortcut: name field (saved on Enter or on focus loss), keys button, usage caption, delete.
private struct UserShortcutRowView: View {
    let row: UserShortcutsSettingsModel.Row
    let model: UserShortcutsSettingsModel
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    @State private var title: String
    @FocusState private var isFocused: Bool

    init(row: UserShortcutsSettingsModel.Row, model: UserShortcutsSettingsModel) {
        self.row = row
        self.model = model
        _title = State(initialValue: row.title)
    }

    private var target: UserShortcutsSettingsModel.Target { .row(row.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                TextField(UserShortcutsSettingsModel.namePlaceholder, text: $title)
                    .focused($isFocused)
                    .onSubmit { commitTitle() }
                Spacer()
                if let usage = row.usageText {
                    Text(usage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button(model.recordingTarget == target ? UserShortcutsSettingsModel.recordingTitle : row.keysText) {
                    model.toggleRecording(for: target)
                }
                .accessibilityLabel(UserShortcutsSettingsModel.rerecordLabel(row.title))
                .disabled(model.isRecording && model.recordingTarget != target)
                Button(UserShortcutsSettingsModel.deleteTitle, role: .destructive) {
                    model.requestDelete(id: row.id)
                }
            }
            if let hint = model.hint, hint.target == target {
                Text(hint.text)
                    .font(.callout)
                    .foregroundStyle(hint.isError ? Color.red : Color.secondary)
            }
        }
        .onChange(of: isFocused) { _, focused in
            if focused {
                // A recording swallows every key; a focused name field must receive typing.
                model.cancelRecording()
            } else {
                commitTitle()
            }
        }
        .onChange(of: isPaneActive) { _, active in
            if !active {
                isFocused = false
            }
        }
        .onDisappear {
            if isFocused {
                commitTitle()
            }
        }
        .onChange(of: row.title) { _, newValue in
            title = newValue
        }
        .accessibilityElement(children: .contain)
    }

    /// Saves the typed name. A refused (empty) name is reverted to the stored name.
    private func commitTitle() {
        model.rename(id: row.id, to: title)
        if let hint = model.hint, hint.target == target, hint.isError {
            title = row.title
        }
    }
}
