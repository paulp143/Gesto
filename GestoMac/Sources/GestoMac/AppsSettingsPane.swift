import GestoCore
import SwiftUI

/// "Apps" tab (issue #73, #74): the app profiles. The list on the left shows the bundled profiles
/// and the user's profiles; the right side shows the selected profile's gestures with the same
/// rows as the "Global" list. Layout only; state lives in `AppProfilesSettingsModel`. No animation,
/// no timers.
struct AppsSettingsPane: View {
    let settings: SettingsModel
    /// Own cache: the menu's cache drops icons of apps that are not in a menu slot.
    let icons: LauncherIconCache
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    /// Kept in `@State`: a recording must survive re-evaluations of the parent.
    @State private var model: AppProfilesSettingsModel
    @State private var draftName = ""
    @State private var showingDeleteConfirmation = false
    @State private var showingFactoryResetConfirmation = false
    @FocusState private var nameFocused: Bool

    init(
        settings: SettingsModel,
        actionMap: ActionMap,
        capture: GestureCaptureController,
        picker: any ApplicationPicker,
        bundledProfiles: [ActionProfile],
        icons: LauncherIconCache = LauncherIconCache()
    ) {
        self.settings = settings
        self.icons = icons
        _model = State(initialValue: AppProfilesSettingsModel(
            settings: settings,
            defaults: actionMap,
            capture: capture,
            picker: picker,
            bundledProfiles: bundledProfiles
        ))
    }

    private var canDeleteSelected: Bool {
        model.selectedProfile.map { !$0.isBundled } ?? false
    }

    /// Ends the recording and the duplicate dialog of the apps tab (tab switch or window close).
    static func endInteractions(model: AppProfilesSettingsModel) {
        model.cancelRecording()
        model.cancelDuplicate()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                profileList
                listButtons
                listMessages
            }
            .frame(width: 170)
            detail
        }
        .onChange(of: model.selectedID) { _, _ in
            draftName = model.selectedProfile?.name ?? ""
        }
        .onAppear {
            draftName = model.selectedProfile?.name ?? ""
        }
        .onDisappear {
            Self.endInteractions(model: model)
            commitName()
        }
        .onChange(of: isPaneActive) { _, active in
            if active {
                if !nameFocused { draftName = model.selectedProfile?.name ?? "" }
            } else {
                Self.endInteractions(model: model)
                commitName()
                nameFocused = false
                showingDeleteConfirmation = false
                showingFactoryResetConfirmation = false
            }
        }
        .bindingDuplicateConfirmation(model: model, userShortcuts: settings.userShortcuts, isActive: isPaneActive)
        .confirmationDialog(
            AppProfilesSettingsModel.deleteConfirmTitle(name: model.selectedProfile?.name ?? ""),
            isPresented: Binding(
                get: { isPaneActive && showingDeleteConfirmation },
                set: { showingDeleteConfirmation = $0 }
            ),
            titleVisibility: .visible
        ) {
            Button(AppProfilesSettingsModel.deleteConfirmButton, role: .destructive) {
                model.deleteSelectedProfile()
            }
        } message: {
            Text(AppProfilesSettingsModel.deleteConfirmMessage(name: model.selectedProfile?.name ?? ""))
        }
        .confirmationDialog(
            AppProfilesSettingsModel.factoryResetConfirmTitle(name: model.selectedProfile?.name ?? ""),
            isPresented: Binding(
                get: { isPaneActive && showingFactoryResetConfirmation },
                set: { showingFactoryResetConfirmation = $0 }
            ),
            titleVisibility: .visible
        ) {
            Button(AppProfilesSettingsModel.factoryResetConfirmButton, role: .destructive) {
                model.resetSelectedProfileToFactory()
            }
        } message: {
            Text(AppProfilesSettingsModel.factoryResetConfirmMessage)
        }
    }

    // MARK: - List

    private var profileList: some View {
        List(selection: Binding(
            get: { model.selectedID },
            set: { newID in
                // Write the name of the profile being left before the selection changes.
                commitName()
                model.select(newID)
            }
        )) {
            ForEach(model.profiles) { item in
                ProfileListRow(item: item, icons: icons)
                    .tag(item.id)
            }
        }
        .disabled(model.isRecording)
    }

    private var listButtons: some View {
        HStack(spacing: 4) {
            Button {
                model.addProfile()
            } label: {
                Image(systemName: "plus")
            }
            .help(AppProfilesSettingsModel.addButton)
            .accessibilityLabel(AppProfilesSettingsModel.addButton)

            Button {
                showingDeleteConfirmation = true
            } label: {
                Image(systemName: "minus")
            }
            .disabled(!canDeleteSelected)
            .help(AppProfilesSettingsModel.deleteButton)
            .accessibilityLabel(AppProfilesSettingsModel.deleteButton)
        }
        .buttonStyle(.borderless)
        .disabled(model.isRecording)
    }

    @ViewBuilder
    private var listMessages: some View {
        if let message = model.errorMessage {
            Text(message)
                .font(.caption)
                .foregroundStyle(.red)
        } else if let message = model.infoMessage {
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Detail

    private var detail: some View {
        Form {
            if let profile = model.selectedProfile {
                if profile.isBundled {
                    bundledSections(profile)
                } else {
                    userSections()
                }
            } else {
                Section {
                    Text(AppProfilesSettingsModel.emptyListMessage)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: nameFocused) { _, focused in
            if !focused {
                commitName()
            }
        }
    }

    @ViewBuilder
    private func userSections() -> some View {
        Section {
            TextField(AppProfilesSettingsModel.nameLabel, text: $draftName)
                .focused($nameFocused)
                .onSubmit { commitName() }
                .disabled(model.isRecording)
        }
        Section {
            ForEach(model.rows) { row in
                BindingRowView(row: row, model: model, settings: settings)
            }
            newGestureRow
        } footer: {
            Text(AppProfilesSettingsModel.footer)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func bundledSections(_ profile: AppProfilesSettingsModel.ProfileItem) -> some View {
        Section {
            Text(profile.name)
            Toggle(
                AppProfilesSettingsModel.enabledToggle,
                isOn: Binding(
                    get: { model.isSelectedProfileEnabled },
                    set: { model.setSelectedProfileEnabled($0) }
                )
            )
            .disabled(model.isRecording)
            if !model.isSelectedProfileEnabled {
                Text(AppProfilesSettingsModel.disabledNote(name: profile.name))
                    .foregroundStyle(.secondary)
            }
        }
        Section {
            ForEach(model.rows) { row in
                BindingRowView(row: row, model: model, settings: settings)
            }
            .disabled(!model.canEditSelectedProfile)
            newGestureRow
                .disabled(!model.canEditSelectedProfile)
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text(AppProfilesSettingsModel.footer)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(AppProfilesSettingsModel.bundledFooter)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button(AppProfilesSettingsModel.factoryResetButton) {
                    showingFactoryResetConfirmation = true
                }
                .disabled(!model.canResetSelectedProfile || model.isRecording)
            }
        }
    }

    /// "Geste hinzufügen": record a gesture, then choose its action from the same menu as the
    /// global list. Shows the pending gesture and its hint.
    private var newGestureRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                if let gesture = model.pendingGesture {
                    Text(gesture.description)
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    if let globalTitle = model.overriddenGlobalTitle(for: gesture) {
                        Text(AppProfilesSettingsModel.overridesCaption(globalTitle: globalTitle))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ActionPickerButton(
                        title: AppProfilesSettingsModel.chooseActionButton,
                        sections: {
                            ActionPickerLayout.sections(groups: model.choiceGroups, selection: nil)
                        },
                        footerActions: [
                            ActionPickerFooterAction(title: GlobalBindingsSettingsModel.activateAppMenuTitle) {
                                model.pickAppForPendingGesture()
                            },
                        ],
                        onSelect: { item in
                            if case .action(let reference) = item { model.choosePendingAction(reference) }
                        }
                    )
                    .frame(maxWidth: 220)
                    Button(AppProfilesSettingsModel.discardButton) {
                        model.discardPendingGesture()
                    }
                } else if model.recordingTarget == .newBinding {
                    Spacer()
                    Button(GlobalBindingsSettingsModel.cancelButton) {
                        model.cancelRecording()
                    }
                    .keyboardShortcut(.cancelAction)
                } else {
                    Spacer()
                    Button(AppProfilesSettingsModel.addGestureButton) {
                        model.startAddingGesture()
                    }
                    .disabled(model.isRecording)
                }
            }
            if model.recordingTarget == .newBinding {
                Text(GlobalBindingsSettingsModel.recordingHint(for: settings.gestureTrigger))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let hint = model.hint, hint.target == .newBinding {
                Text(hint.text)
                    .font(.caption)
                    .foregroundStyle(hint.isError ? .red : .secondary)
            }
        }
    }

    /// Writes the name field's text when the user leaves the field. A refused name is replaced by
    /// the stored one.
    private func commitName() {
        guard let profile = model.selectedProfile, !profile.isBundled else { return }
        if draftName != profile.name {
            model.renameSelectedProfile(to: draftName)
        }
        draftName = model.selectedProfile?.name ?? profile.name
    }
}

/// One profile in the list: icon, name and, for bundled profiles, the caption.
private struct ProfileListRow: View {
    let item: AppProfilesSettingsModel.ProfileItem
    let icons: LauncherIconCache

    var body: some View {
        HStack(spacing: 8) {
            if let app = item.app {
                let icon = icons.icon(for: app)
                Image(nsImage: icon.image)
                    .resizable()
                    .frame(width: 22, height: 22)
                    .opacity(icon.isAvailable ? 1 : 0.45)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if item.isBundled {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var caption: String {
        if !item.isEnabled {
            return AppProfilesSettingsModel.bundledOffCaption
        } else if item.hasChanges {
            return AppProfilesSettingsModel.bundledChangedCaption
        } else {
            return AppProfilesSettingsModel.bundledCaption
        }
    }
}
