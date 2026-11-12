import SwiftUI

/// Models and actions the settings panes need. Built once by `AppDelegate`.
@MainActor
struct SettingsDependencies {
    let status: GestureStatusModel
    let settings: SettingsModel
    let launchAtLogin: LaunchAtLoginModel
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
        .frame(width: 480, height: 300)
    }

    /// Plug-in point for the panes: #50 (general) and #51 (permissions) are done;
    /// #52/#53 replace the gestures placeholder.
    @ViewBuilder
    private func pane(for tab: SettingsTab) -> some View {
        switch tab {
        case .general:
            GeneralSettingsPane(settings: dependencies.settings, launchAtLogin: dependencies.launchAtLogin)
        case .gestures:
            SettingsPlaceholderPane(tab: tab)
        case .permissions:
            PermissionsSettingsPane(
                status: dependencies.status,
                openAccessibilitySettings: dependencies.openAccessibilitySettings
            )
        }
    }
}

/// Static placeholder until the section's issue lands. No animation, no timers.
struct SettingsPlaceholderPane: View {
    let tab: SettingsTab

    static let placeholderText = "Dieser Bereich folgt in einer späteren Version."

    var body: some View {
        VStack(spacing: 8) {
            Text(tab.title)
                .font(.title2)
                .accessibilityAddTraits(.isHeader)
            Text(Self.placeholderText)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
