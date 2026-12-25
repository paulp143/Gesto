import GestoCore
import SwiftUI

/// "Gesten" tab (issues #52, #53, #56, #25, #72, #75): the global list where every gesture's action is
/// chosen (#72), with on/off switch per action (#53), the own shortcuts (#75), plus planned actions without gesture.
/// Layout only; content comes from `GestureOverview` and `GlobalBindingsSettingsModel`.
/// No animation, no timers.
struct GesturesSettingsPane: View {
    let settings: SettingsModel
    let plannedSection: GestureOverviewSection?
    /// Lets the event tap tell presses in the drawing field apart.
    private let gestureDialog: GestureDialogPresence
    private let actionMap: ActionMap
    /// The open "new gesture" dialog, `nil` while it is closed.
    @State private var newGesture: NewGestureModel?
    @Environment(\.isSettingsPaneActive) private var isPaneActive
    /// Kept in `@State`: a recording must survive re-evaluations of the parent.
    @State private var globalBindings: GlobalBindingsSettingsModel
    /// Own shortcuts of issue #75; kept in `@State` like the recording above.
    @State private var userShortcuts: UserShortcutsSettingsModel

    /// Placeholder of the search field and the text for an empty result (issue #177). Equal to Linux.
    static var searchPrompt: String {
        Localization.text(
            de: "Gesten suchen (z. B. ↓→, rechts, Zurück)",
            en: "Search gestures (e.g. ↓→, right, Back)"
        )
    }
    static var noResultsText: String { Localization.text(de: "Keine passenden Gesten", en: "No matching gestures") }
    static var clearSearchLabel: String { Localization.text(de: "Suche löschen", en: "Clear search") }

    /// Text of the search field. Local to the pane: a search ends with the window.
    @State private var searchText = ""

    static var pausedHint: String {
        Localization.text(
            de: "Gesten sind unter „Allgemein“ ausgeschaltet. Die Einstellungen hier gelten, sobald Gesten wieder erkannt werden.",
            en: "Gestures are turned off under “General”. The settings here apply as soon as gestures are recognized again."
        )
    }

    init(
        settings: SettingsModel,
        gestureDialog: GestureDialogPresence,
        actionMap: ActionMap,
        capture: GestureCaptureController,
        bundledBundleIdentifiers: [String] = [],
        planned: [PlannedAction] = PlannedAction.catalog,
        globalBindings: GlobalBindingsSettingsModel? = nil
    ) {
        self.settings = settings
        self.gestureDialog = gestureDialog
        self.actionMap = actionMap
        self.plannedSection = GestureOverview.plannedSection(planned)
        _globalBindings = State(initialValue: globalBindings ?? GlobalBindingsSettingsModel(
            settings: settings,
            defaults: actionMap,
            capture: capture
        ))
        _userShortcuts = State(initialValue: UserShortcutsSettingsModel(
            settings: settings,
            bundledBundleIdentifiers: bundledBundleIdentifiers
        ))
    }

    /// Ends recordings and open dialogs of the gestures tab (tab switch or window close).
    static func endInteractions(
        globalBindings: GlobalBindingsSettingsModel,
        userShortcuts: UserShortcutsSettingsModel,
        newGesture: NewGestureModel? = nil
    ) {
        newGesture?.end()
        globalBindings.cancelRecording()
        globalBindings.cancelDuplicate()
        userShortcuts.cancelRecording()
        userShortcuts.cancelDelete()
    }

    /// The hint shows while gesture recognition is paused in the general tab.
    var showsPausedHint: Bool {
        !settings.gesturesEnabled
    }

    var body: some View {
        Form {
            if showsPausedHint {
                Section {
                    Text(Self.pausedHint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            // Not `.searchable`: every pane stays mounted in the settings window, so their toolbar search
            // fields would collide.
            Section {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    TextField(Self.searchPrompt, text: $searchText)
                        .textFieldStyle(.roundedBorder)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Self.clearSearchLabel)
                    }
                }
            }
            GlobalBindingsSection(
                model: globalBindings,
                settings: settings,
                query: GestureSearchQuery(searchText),
                onNewGesture: openNewGesture
            )
            UserShortcutsSection(model: userShortcuts)
            if let plannedSection {
                sectionView(plannedSection)
            }
        }
        .formStyle(.grouped)
        // On the form, not on the section: modifiers of a `Group` apply to each of its children.
        .sheet(item: $newGesture) { model in
            NewGestureSheet(model: model, settings: settings, presence: gestureDialog)
        }
        .onDisappear {
            endInteractions()
        }
        .onChange(of: isPaneActive) { _, active in
            if !active {
                endInteractions()
            }
        }
    }

    private func endInteractions() {
        Self.endInteractions(globalBindings: globalBindings, userShortcuts: userShortcuts, newGesture: newGesture)
        newGesture = nil
    }

    private func openNewGesture() {
        // Running recordings and questions end first; the dialog is the only input from here on.
        Self.endInteractions(globalBindings: globalBindings, userShortcuts: userShortcuts)
        newGesture = NewGestureModel(scope: .global, settings: settings, defaults: actionMap)
    }

    @ViewBuilder
    private func sectionView(_ section: GestureOverviewSection) -> some View {
        Section {
            if section.rows.isEmpty {
                Text(section.emptyText)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(section.rows) { row in
                    GestureOverviewRowView(row: row, settings: settings)
                }
            }
        } header: {
            SettingsSectionHeader(title: section.title, systemImage: "clock")
        } footer: {
            if let footer = section.footer {
                Text(footer)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// One row: arrow badge, action title, shortcut and, for bound gestures, the action switch.
private struct GestureOverviewRowView: View {
    let row: GestureOverviewRow
    @Bindable var settings: SettingsModel

    var body: some View {
        if let action = row.action {
            Toggle(isOn: $settings[isActionEnabled: action]) {
                content(isEnabled: settings.isActionEnabled(action))
            }
            .accessibilityLabel(row.accessibilityLabel)
        } else {
            content(isEnabled: false)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.accessibilityLabel)
        }
    }

    private func content(isEnabled: Bool) -> some View {
        HStack(spacing: 10) {
            if !row.gestureSymbols.isEmpty {
                Text(row.gestureSymbols)
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 36)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    .accessibilityHidden(true)
            }
            if row.action == nil {
                VStack(alignment: .leading) {
                    Text(row.actionTitle)
                    Text(GestureOverview.plannedCaption)
                        .font(.caption)
                }
            } else {
                Text(row.actionTitle)
                    .foregroundStyle(isEnabled ? .primary : .secondary)
            }
            Spacer()
            if let shortcut = row.shortcutText {
                Text(shortcut)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}
