import GestoCore
import SwiftUI

/// "Such-Menü" tab (issue #229): the web searches and the fixed Spotlight and Finder entries as one list,
/// a switch per row, reordered by dragging or with the arrow buttons, and a bar with +, −, edit below.
/// Spotlight and Finder can be switched and moved but not edited or removed. Layout only; the state and
/// the rules live in `SearchMenuSettingsModel`. No animation, no timers.
struct SearchMenuSettingsPane: View {
    @State private var model: SearchMenuSettingsModel
    @State private var isConfirmingReset = false
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    private let introText: String

    /// Height of one list row: room for the name and the address below it.
    static let rowHeight: CGFloat = 40

    /// Height of a list with `rowCount` rows, at least one. Every row shows (at most
    /// `SearchMenuEntry.maximumCount`), so only the page scrolls, never a list inside it.
    static func listHeight(rowCount: Int) -> CGFloat {
        CGFloat(max(rowCount, 1)) * rowHeight + 6
    }

    init(settings: SettingsModel, defaults: ActionMap) {
        _model = State(initialValue: SearchMenuSettingsModel(settings: settings))
        introText = SearchMenuSettingsModel.intro(
            gestures: settings.settings.globalGestures(for: .builtIn(.searchMenu), defaults: defaults),
            enabled: settings.isActionEnabled(.searchMenu)
        )
    }

    var body: some View {
        Form {
            Section {
                Text(introText)
                    .foregroundStyle(.secondary)
            }
            Section {
                entryList
                bar
            } header: {
                SettingsSectionHeader(title: "Suchmaschinen", systemImage: "magnifyingglass")
            } footer: {
                Text(SearchMenuSettingsModel.footer)
                    .foregroundStyle(.secondary)
            }
            Section {
                HStack {
                    Spacer()
                    Button(SearchMenuSettingsModel.resetTitle) { isConfirmingReset = true }
                        .disabled(!model.isModified)
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(
            SearchMenuSettingsModel.resetTitle,
            isPresented: Binding(
                get: { isPaneActive && isConfirmingReset },
                set: { isConfirmingReset = $0 }
            )
        ) {
            Button(SearchMenuSettingsModel.resetTitle, role: .destructive) { model.resetToDefaults() }
        } message: {
            Text(SearchMenuSettingsModel.resetMessage)
        }
        .sheet(isPresented: Binding(
            get: { isPaneActive && model.isEditorPresented },
            set: { model.isEditorPresented = $0 }
        )) {
            editor
        }
    }

    // MARK: - List

    private var entryList: some View {
        List(selection: Binding(
            get: { model.selectedID },
            set: { model.selectedID = $0 }
        )) {
            ForEach(model.rows) { row in
                entryRow(row)
                    .tag(row.id)
            }
            .onMove { model.move(fromOffsets: $0, toOffset: $1) }
        }
        .listStyle(.bordered(alternatesRowBackgrounds: false))
        .environment(\.defaultMinListRowHeight, Self.rowHeight)
        .frame(height: Self.listHeight(rowCount: model.rows.count))
    }

    private func entryRow(_ row: SearchMenuSettingsModel.Row) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(row.title)
                    .lineLimit(1)
                    .foregroundStyle(row.isEnabled ? Color.primary : Color.secondary)
                if let subtitle = row.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { row.isEnabled },
                set: { model.setEnabled(id: row.id, $0) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small)
            .accessibilityLabel(SearchMenuSettingsModel.inMenuLabel(row.title))
        }
    }

    private var bar: some View {
        HStack(spacing: 4) {
            Button {
                model.beginAdd()
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityLabel(SearchMenuSettingsModel.addTitle)
            Button {
                model.removeSelected()
            } label: {
                Image(systemName: "minus")
            }
            .disabled(!model.canRemove)
            .accessibilityLabel(SearchMenuSettingsModel.removeSelectedTitle)
            Button {
                model.beginEdit()
            } label: {
                Image(systemName: "pencil")
            }
            .disabled(!model.canEdit)
            .accessibilityLabel(SearchMenuSettingsModel.editSelectedTitle)
            Spacer()
            Button {
                model.moveSelectedUp()
            } label: {
                Image(systemName: "chevron.up")
            }
            .disabled(!model.canMoveUp)
            .accessibilityLabel(SearchMenuSettingsModel.moveUpTitle)
            Button {
                model.moveSelectedDown()
            } label: {
                Image(systemName: "chevron.down")
            }
            .disabled(!model.canMoveDown)
            .accessibilityLabel(SearchMenuSettingsModel.moveDownTitle)
        }
        .buttonStyle(.borderless)
    }

    // MARK: - Editor

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.editingID == nil ? SearchMenuSettingsModel.addTitle : SearchMenuSettingsModel.editTitle)
                .font(.headline)
            TextField(SearchMenuSettingsModel.nameLabel, text: Binding(
                get: { model.editorName },
                set: { model.editorName = $0 }
            ))
            TextField(SearchMenuSettingsModel.urlPlaceholder, text: Binding(
                get: { model.editorURL },
                set: { model.editorURL = $0 }
            ))
            if let error = model.editorError {
                Text(error)
                    .foregroundStyle(.red)
                    .font(.caption)
            }
            HStack {
                Spacer()
                Button(SearchMenuSettingsModel.cancelTitle) { model.isEditorPresented = false }
                    .keyboardShortcut(.cancelAction)
                Button(SearchMenuSettingsModel.saveTitle) { model.submitEditor() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
