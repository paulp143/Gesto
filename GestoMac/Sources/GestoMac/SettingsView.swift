import GestoCore
import SwiftUI

/// Models and actions the settings panes need. Built once by `AppDelegate`.
@MainActor
struct SettingsDependencies {
    let status: GestureStatusModel
    let settings: SettingsModel
    let launchAtLogin: LaunchAtLoginModel
    /// Default global bindings; the user's changes come from the settings.
    let actionMap: ActionMap
    let openAccessibilitySettings: @MainActor () -> Void
    /// Icons of the app menu tab. Shared with the menu panel, so both show the same images.
    let launcherIcons: LauncherIconCache
    /// Asks the user for an app in the app menu tab.
    let applicationPicker: any ApplicationPicker
    /// Records gestures in the gestures tab.
    let gestureCapture: GestureCaptureController
    /// Asks the user for an app in the apps tab (issue #73).
    let profileApplicationPicker: any ApplicationPicker
    /// Profiles shipped in the app bundle, shown in the apps tab (issue #73).
    let bundledProfiles: @MainActor () -> [ActionProfile]
}

/// Root of the settings window: one tab per `SettingsTab`.
struct SettingsView: View {
    @Bindable var selection: SettingsTabSelection
    let dependencies: SettingsDependencies

    /// VoiceOver name of the tab switcher.
    static let tabPickerLabel = "Bereich"
    static let windowWidth: CGFloat = 760
    static let windowHeight: CGFloat = 540

    var body: some View {
        pane(for: selection.tab)
            .padding()
            .frame(width: Self.windowWidth, height: Self.windowHeight)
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

    /// Plug-in point for the panes: #50 (general), #51 (permissions), #52/#53/#56 (gestures), #73/#74 (apps) and #24 (app menu).
    @ViewBuilder
    private func pane(for tab: SettingsTab) -> some View {
        switch tab {
        case .general:
            GeneralSettingsPane(settings: dependencies.settings, launchAtLogin: dependencies.launchAtLogin)
        case .gestures:
            GesturesSettingsPane(
                settings: dependencies.settings,
                actionMap: dependencies.actionMap,
                capture: dependencies.gestureCapture,
                bundledBundleIdentifiers: dependencies.bundledProfiles().map(\.bundleIdentifier)
            )
        case .apps:
            AppsSettingsPane(
                settings: dependencies.settings,
                actionMap: dependencies.actionMap,
                capture: dependencies.gestureCapture,
                picker: dependencies.profileApplicationPicker,
                bundledProfiles: dependencies.bundledProfiles()
            )
        case .appMenu:
            AppMenuSettingsPane(
                settings: dependencies.settings,
                icons: dependencies.launcherIcons,
                picker: dependencies.applicationPicker,
                defaults: dependencies.actionMap
            )
        case .permissions:
            PermissionsSettingsPane(
                status: dependencies.status,
                openAccessibilitySettings: dependencies.openAccessibilitySettings
            )
        }
    }
}
