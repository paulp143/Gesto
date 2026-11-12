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

    var body: some View {
        TabView(selection: $selection.tab) {
            ForEach(SettingsTab.allCases) { tab in
                pane(for: tab)
                    .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                    .tag(tab)
            }
        }
        .padding()
        .frame(width: 560, height: 460)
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
