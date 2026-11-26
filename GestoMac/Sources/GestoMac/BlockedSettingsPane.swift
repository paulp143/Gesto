import GestoCore
import SwiftUI

/// "Gesperrt" tab (issues #106, #113): blocked apps and websites as two lists like the ones in
/// System Settings: icon, name and a switch per row (on = blocked, off = paused but kept), a +/− bar
/// below. Layout only; state lives in `BlockedSettingsModel`. No animation, no timers, no
/// Accessibility read while laying out.
struct BlockedSettingsPane: View {
    @State private var model: BlockedSettingsModel
    @State private var isPresentingSiteSheet = false
    @Environment(\.isSettingsPaneActive) private var isPaneActive

    /// Height of one list row, and the number of rows a list shows before it scrolls.
    static let rowHeight: CGFloat = 28
    static let maximumVisibleRows = 6

    /// Height of a list with `rowCount` rows: at least one row (room for the empty hint), at most
    /// `maximumVisibleRows`. A fixed height keeps the grouped form from growing with the list.
    static func listHeight(rowCount: Int) -> CGFloat {
        CGFloat(min(max(rowCount, 1), maximumVisibleRows)) * rowHeight + 6
    }

    init(
        settings: SettingsModel,
        picker: any ApplicationPicker,
        currentHost: @escaping @MainActor () -> String?,
        ownBundleIdentifier: String?,
        icons: LauncherIconCache = LauncherIconCache()
    ) {
        _model = State(initialValue: BlockedSettingsModel(
            settings: settings,
            picker: picker,
            currentHost: currentHost,
            ownBundleIdentifier: ownBundleIdentifier,
            icons: icons
        ))
    }

    var body: some View {
        Form {
            Section {
                Text(BlockedSettingsModel.intro)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                appList
                listBar(
                    removeTitle: BlockedSettingsModel.removeAppTitle,
                    canRemove: model.canRemoveApp,
                    remove: { model.removeSelectedApp() }
                ) {
                    Button {
                        model.addApp()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help(BlockedSettingsModel.addAppTitle)
                    .accessibilityLabel(BlockedSettingsModel.addAppTitle)
                }
            } header: {
                SettingsSectionHeader(title: BlockedSettingsModel.appsHeader, systemImage: "app.badge")
            } footer: {
                footer(BlockedSettingsModel.appsFooter, message: model.appMessage)
            }
            Section {
                siteList
                listBar(
                    removeTitle: BlockedSettingsModel.removeSiteTitle,
                    canRemove: model.canRemoveSite,
                    remove: { model.removeSelectedSite() }
                ) {
                    addSiteMenu
                }
            } header: {
                SettingsSectionHeader(title: BlockedSettingsModel.sitesHeader, systemImage: "globe")
            } footer: {
                footer(BlockedSettingsModel.sitesFooter, message: model.siteMessage)
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: Binding(
            get: { isPaneActive && isPresentingSiteSheet },
            set: { isPresentingSiteSheet = $0 }
        )) {
            BlockedSiteInputSheet(model: model)
        }
    }

    // MARK: - Apps

    private var appList: some View {
        List(selection: Binding(
            get: { model.selectedAppID },
            set: { model.selectedAppID = $0 }
        )) {
            ForEach(model.appRows) { row in
                appRow(row)
                    .tag(row.id)
            }
        }
        .listStyle(.bordered(alternatesRowBackgrounds: false))
        .frame(height: Self.listHeight(rowCount: model.appRows.count))
        .overlay {
            if model.appRows.isEmpty {
                Text(BlockedSettingsModel.emptyAppsText)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func appRow(_ row: BlockedSettingsModel.AppRow) -> some View {
        let icon = model.icon(for: row.app)
        return HStack(spacing: 8) {
            Image(nsImage: icon.image)
                .resizable()
                .frame(width: 20, height: 20)
                .opacity(icon.isAvailable ? 1 : 0.45)
                .accessibilityHidden(true)
            Text(row.app.name)
                .lineLimit(1)
                .foregroundStyle(row.isBlocked ? Color.primary : Color.secondary)
            Spacer()
            Toggle("", isOn: Binding(
                get: { row.isBlocked },
                set: { model.setApp(bundleIdentifier: row.id, blocked: $0) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small)
            .accessibilityLabel(BlockedSettingsModel.toggleAccessibilityLabel(row.app.name))
        }
    }

    // MARK: - Websites

    private var siteList: some View {
        List(selection: Binding(
            get: { model.selectedSite },
            set: { model.selectedSite = $0 }
        )) {
            ForEach(model.siteRows) { row in
                siteRow(row)
                    .tag(row.id)
            }
        }
        .listStyle(.bordered(alternatesRowBackgrounds: false))
        .frame(height: Self.listHeight(rowCount: model.siteRows.count))
        .overlay {
            if model.siteRows.isEmpty {
                Text(BlockedSettingsModel.emptySitesText)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func siteRow(_ row: BlockedSettingsModel.SiteRow) -> some View {
        HStack(spacing: 8) {
            Image(systemName: row.symbolName)
                .frame(width: 20)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(row.title)
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(row.isBlocked ? Color.primary : Color.secondary)
            Spacer()
            Toggle("", isOn: Binding(
                get: { row.isBlocked },
                set: { model.setSite(row.id, blocked: $0) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small)
            .accessibilityLabel(BlockedSettingsModel.toggleAccessibilityLabel(row.title))
        }
    }

    /// "+" of the website list: type in a domain or link, or take the page of the browser.
    private var addSiteMenu: some View {
        Menu {
            Button(BlockedSettingsModel.enterSiteTitle) {
                model.beginSiteInput()
                isPresentingSiteSheet = true
            }
            Button(BlockedSettingsModel.currentSiteTitle) {
                model.disableCurrentSite()
            }
        } label: {
            Image(systemName: "plus")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(BlockedSettingsModel.addSiteTitle)
        .accessibilityLabel(BlockedSettingsModel.addSiteTitle)
    }

    // MARK: - Shared

    /// The +/− bar below a list, like the one in System Settings. Same pattern as `AppsSettingsPane`.
    private func listBar<Add: View>(
        removeTitle: String,
        canRemove: Bool,
        remove: @escaping () -> Void,
        @ViewBuilder add: () -> Add
    ) -> some View {
        HStack(spacing: 4) {
            add()
            Button(action: remove) {
                Image(systemName: "minus")
            }
            .disabled(!canRemove)
            .help(removeTitle)
            .accessibilityLabel(removeTitle)
            Spacer()
        }
        .buttonStyle(.borderless)
        .padding(.top, 4)
    }

    private func footer(_ text: String, message: BlockedSettingsModel.Message?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text)
            if let message {
                Text(message.text)
                    .foregroundStyle(message.isError ? Color.red : Color.secondary)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

/// Sheet of the "+" menu: asks for a domain or link and says what it would block. Return adds,
/// Esc cancels. Logic lives in `BlockedSettingsModel`.
private struct BlockedSiteInputSheet: View {
    @Bindable var model: BlockedSettingsModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(BlockedSettingsModel.siteSheetTitle)
                .font(.headline)
            Text(BlockedSettingsModel.siteSheetMessage)
                .font(.callout)
                .foregroundStyle(.secondary)

            TextField(BlockedSettingsModel.siteInputPlaceholder, text: $model.siteInput)
                .focused($isFieldFocused)
                .onSubmit(submit)

            // The preview wins over an old error: once the text is valid again the error is stale.
            if let preview = model.siteInputPreview {
                Text(preview)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if let error = model.siteInputError {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(Color.red)
            }

            HStack {
                Spacer()
                Button(BlockedSettingsModel.cancelTitle, role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button(BlockedSettingsModel.addTitle) {
                    submit()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canSubmitSiteInput)
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear { isFieldFocused = true }
    }

    private func submit() {
        if model.submitSiteInput() { dismiss() }
    }
}
