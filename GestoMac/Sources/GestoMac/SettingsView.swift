import GestoCore
import SwiftUI

/// Models and actions the settings panes need. Built once by `AppDelegate`.
@MainActor
struct SettingsDependencies {
    let status: GestureStatusModel
    let settings: SettingsModel
    let launchAtLogin: LaunchAtLoginModel
    /// Bindings shown in the gestures tab; the same map drives the hot path.
    let actionMap: ActionMap
    let openAccessibilitySettings: @MainActor () -> Void
}

/// Root of the settings window: one tab per `SettingsTab`.
struct SettingsView: View {
    @Bindable var selection: SettingsTabSelection
    let dependencies: SettingsDependencies

    /// VoiceOver name of the tab switcher.
    static let tabPickerLabel = "Bereich"

    var body: some View {
        pane(for: selection.tab)
            .padding()
            .frame(width: 560, height: 460)
            .toolbar {
                // Native segmented control in the window toolbar: on macOS 26 and later the
                // system draws it as a Liquid Glass capsule with a draggable thumb. Animation,
                // keyboard, VoiceOver and "Bewegung reduzieren" come from the system.
                ToolbarItem(placement: .principal) {
                    Picker(Self.tabPickerLabel, selection: $selection.tab) {
                        ForEach(SettingsTab.allCases) { tab in
                            // Icon only; the name shows as a tooltip on hover and is read by
                            // VoiceOver. Icon plus text left the segmented control invisible.
                            Label(tab.title, systemImage: tab.systemImage)
                                .labelStyle(.iconOnly)
                                .help(tab.title)
                                .tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            }
    }

    /// Plug-in point for the panes: #50 (general), #51 (permissions) and #52/#53/#56 (gestures).
    @ViewBuilder
    private func pane(for tab: SettingsTab) -> some View {
        switch tab {
        case .general:
            GeneralSettingsPane(settings: dependencies.settings, launchAtLogin: dependencies.launchAtLogin)
        case .gestures:
            GesturesSettingsPane(settings: dependencies.settings, actionMap: dependencies.actionMap)
        case .permissions:
            PermissionsSettingsPane(
                status: dependencies.status,
                openAccessibilitySettings: dependencies.openAccessibilitySettings
            )
        }
    }
}
