import GestoCore
import SwiftUI

/// "Gesten" tab (issues #52, #53, #56): bound gestures with action, shortcut and an on/off
/// switch per action, plus planned actions without gesture. Layout only; content comes from
/// `GestureOverview`. No animation, no timers.
struct GesturesSettingsPane: View {
    let settings: SettingsModel
    let sections: [GestureOverviewSection]

    static let pausedHint = "Gesten sind unter „Allgemein“ ausgeschaltet. Die Schalter hier gelten, sobald Gesten wieder erkannt werden."

    init(settings: SettingsModel, actionMap: ActionMap, planned: [PlannedAction] = PlannedAction.catalog) {
        self.settings = settings
        self.sections = GestureOverview.sections(global: actionMap, planned: planned)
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
            ForEach(sections) { section in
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
                    Text(section.title)
                } footer: {
                    if let footer = section.footer {
                        Text(footer)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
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
