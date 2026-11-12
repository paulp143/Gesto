import SwiftUI

/// Root of the settings window: one tab per `SettingsTab`.
struct SettingsView: View {
    @Bindable var selection: SettingsTabSelection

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

    /// Plug-in point for issues #50–#53: each issue replaces one case with its real pane.
    @ViewBuilder
    private func pane(for tab: SettingsTab) -> some View {
        switch tab {
        case .general: SettingsPlaceholderPane(tab: tab)
        case .gestures: SettingsPlaceholderPane(tab: tab)
        case .permissions: SettingsPlaceholderPane(tab: tab)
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
