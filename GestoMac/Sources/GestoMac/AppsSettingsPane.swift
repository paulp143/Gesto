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
    /// Lets the event tap tell presses in the drawing field apart.
    private let gestureDialog: GestureDialogPresence
    private let actionMap: ActionMap
    /// The open "new gesture" dialog, `nil` while it is closed.
    @State private var newGesture: NewGestureModel?
    /// Kept in `@State`: a recording must survive re-evaluations of the parent.
    @State private var model: AppProfilesSettingsModel
    @State private var draftName = ""
    @State private var showingDeleteConfirmation = false
    @State private var showingFactoryResetConfirmation = false
    @FocusState private var nameFocused: Bool

    init(
        settings: SettingsModel,
        gestureDialog: GestureDialogPresence,
        actionMap: ActionMap,
        capture: GestureCaptureController,
        picker: any ApplicationPicker,
        bundledProfiles: [ActionProfile],
        icons: LauncherIconCache = LauncherIconCache()
    ) {
        self.settings = settings
        self.gestureDialog = gestureDialog
        self.actionMap = actionMap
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

    /// Ends the recording, the duplicate dialog and the new gesture dialog of the apps tab (tab switch or
    /// window close).
    static func endInteractions(model: AppProfilesSettingsModel, newGesture: NewGestureModel? = nil) {
        newGesture?.end()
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
        .sheet(item: $newGesture) { dialog in
            NewGestureSheet(model: dialog, settings: settings, presence: gestureDialog)
        }
        // The dialog belongs to one profile: it ends with a switch and when the profile is turned off.
        .onChange(of: model.newGestureScope == nil) { _, unavailable in
            if unavailable { endNewGesture() }
        }
        .onChange(of: model.selectedID) { _, _ in
            endNewGesture()
            draftName = model.selectedProfile?.name ?? ""
        }
        .onAppear {
            draftName = model.selectedProfile?.name ?? ""
        }
        .onDisappear {
            endInteractions()
            commitName()
        }
        .onChange(of: isPaneActive) { _, active in
            if active {
                if !nameFocused { draftName = model.selectedProfile?.name ?? "" }
            } else {
                endInteractions()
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

    // MARK: - New gesture

    private func endInteractions() {
        Self.endInteractions(model: model, newGesture: newGesture)
        newGesture = nil
    }

    private func endNewGesture() {
        newGesture?.end()
        newGesture = nil
    }

    private func openNewGesture() {
        // Running recordings, questions and the name field end first.
        Self.endInteractions(model: model)
        nameFocused = false
        commitName()
        guard let scope = model.newGestureScope else { return }
        newGesture = NewGestureModel(scope: scope, settings: settings, defaults: actionMap)
    }

    // MARK: - List

    private var profileList: some View {
        List(selection: Binding(
            get: { model.selectedID },
            set: { newID in
                // Write the name of the profile being left before the selection changes.
                commitName()
                model.listSelectionChanged(newID)
            }
        )) {
            ForEach(model.otherProfiles) { item in
                ProfileListRow(item: item, icons: icons)
                    .tag(item.id)
            }
            if !model.browserProfiles.isEmpty {
                DisclosureGroup(isExpanded: Binding(
                    get: { model.isBrowserGroupExpanded },
                    set: { model.setBrowserGroupExpanded($0) }
                )) {
                    ForEach(model.browserProfiles) { item in
                        ProfileListRow(item: item, icons: icons)
                            .tag(item.id)
                    }
                } label: {
                    // The whole header row opens the group, not only the disclosure triangle.
                    Text(AppProfilesSettingsModel.browserGroupTitle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            // The triangle animates on its own; a tap on the header needs the same animation.
                            withAnimation {
                                model.setBrowserGroupExpanded(!model.isBrowserGroupExpanded)
                            }
                        }
                }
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
                .onChange(of: draftName) { _, draft in
                    model.nameDraftChanged(draft)
                }
                .disabled(model.isRecording)
            if let nameError = model.nameError {
                Text(nameError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            Toggle(
                AppProfilesSettingsModel.browserToggle,
                isOn: Binding(
                    get: { model.isSelectedProfileBrowser },
                    set: { model.setSelectedProfileIsBrowser($0) }
                )
            )
            .disabled(model.isRecording)
            Text(AppProfilesSettingsModel.browserToggleNote)
                .font(.caption)
                .foregroundStyle(.secondary)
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

    /// "Geste hinzufügen": opens the dialog that creates a gesture.
    private var newGestureRow: some View {
        HStack {
            Spacer()
            Button(AppProfilesSettingsModel.addGestureButton) {
                openNewGesture()
            }
            .disabled(model.isRecording)
        }
    }

    /// Writes the name field's text when the user leaves the field. A refused name is replaced by
    /// the stored one.
    private func commitName() {
        draftName = model.commitName(draftName)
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
