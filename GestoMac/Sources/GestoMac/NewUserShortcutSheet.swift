import GestoCore
import SwiftUI

/// Sheet opened from a gesture's action menu (issue #75): records the keys and a name, adds the
/// shortcut and binds it to `gesture` in one step. Recording logic lives in `UserShortcutsSettingsModel`.
/// Title of the sheet; a file-level property because generic types cannot store static properties.
private var newUserShortcutSheetTitle: String { Localization.text(de: "Eigenes Tastenkürzel aufnehmen", en: "Record Custom Keyboard Shortcut") }

struct NewUserShortcutSheet<Model: BindingListModel>: View {
    let gesture: GestoGesture
    let listModel: Model
    @State private var shortcuts: UserShortcutsSettingsModel
    @FocusState private var isNameFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(gesture: GestoGesture, listModel: Model, settings: SettingsModel) {
        self.gesture = gesture
        self.listModel = listModel
        _shortcuts = State(initialValue: UserShortcutsSettingsModel(
            settings: settings,
            bundledBundleIdentifiers: []
        ))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(newUserShortcutSheetTitle)
                .font(.headline)
            Text(Localization.text(de: "Geste \(gesture.description)", en: "Gesture \(gesture.description)"))
                .foregroundStyle(.secondary)

            TextField(UserShortcutsSettingsModel.namePlaceholder, text: Bindable(shortcuts).draftTitle)
                .focused($isNameFocused)
                .onChange(of: isNameFocused) { _, focused in
                    // A recording swallows every key; a focused name field must receive typing.
                    if focused { shortcuts.cancelRecording() }
                }

            Button(keysButtonTitle) {
                shortcuts.toggleRecording(for: .draft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let hint = shortcuts.hint, hint.target == .draft {
                Text(hint.text)
                    .font(.callout)
                    .foregroundStyle(hint.isError ? Color.red : Color.secondary)
            }

            HStack {
                Spacer()
                Button(UserShortcutsSettingsModel.cancelTitle, role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(UserShortcutsSettingsModel.addTitle) {
                    add()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!shortcuts.canAddDraft)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onDisappear {
            shortcuts.cancelRecording()
        }
    }

    private var keysButtonTitle: String {
        if shortcuts.recordingTarget == .draft {
            return UserShortcutsSettingsModel.recordingTitle
        }
        return shortcuts.draftKeysText ?? UserShortcutsSettingsModel.recordTitle
    }

    private func add() {
        guard let added = shortcuts.addDraft() else { return }
        listModel.setAction(.userShortcut(id: added.id), for: gesture)
        dismiss()
    }
}
