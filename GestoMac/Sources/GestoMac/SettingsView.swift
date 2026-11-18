import AppKit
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
    /// Opens the onboarding tutorial at step 1 regardless of the one-time flag (issue #103).
    let startTutorial: @MainActor () -> Void
    /// Asks for an app to block in the "Gesperrt" tab (issue #113).
    let blockedApplicationPicker: any ApplicationPicker
    /// Host of the page in the last active app other than Gesto; `nil` if none is readable (issue #113).
    let currentSiteHost: @MainActor () -> String?
    /// Gesto's bundle identifier; Gesto itself cannot be blocked (issue #113).
    let ownBundleIdentifier: String?
}

// MARK: - Pane activity

private struct SettingsPaneActiveKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// `false` while a settings pane is mounted but hidden behind another tab. Panes end
    /// recordings and dialogs and drop keyboard focus when it turns `false`.
    var isSettingsPaneActive: Bool {
        get { self[SettingsPaneActiveKey.self] }
        set { self[SettingsPaneActiveKey.self] = newValue }
    }
}

extension View {
    /// Shows the selected pane; hides an inactive one from drawing, mouse, keyboard focus,
    /// keyboard shortcuts and VoiceOver, and tells it through the environment.
    ///
    /// Uses `NSView.isHidden` instead of SwiftUI `.disabled(!isActive)` + `.opacity(0)`:
    /// `isHidden` removes the entire AppKit subtree from drawing, hit-testing, the key-view
    /// loop, keyboard equivalents and VoiceOver without triggering SwiftUI's recursive
    /// disabled-style traversal on tab switches.
    func settingsPaneActivity(_ isActive: Bool) -> some View {
        SettingsPaneContainer(isActive: isActive) {
            self
        }
    }
}

/// Hosts one mounted tab inside an `NSHostingView` whose `isHidden` tracks `isActive`.
private struct SettingsPaneContainer<Content: View>: NSViewRepresentable {
    let isActive: Bool
    let content: Content

    init(isActive: Bool, @ViewBuilder content: () -> Content) {
        self.isActive = isActive
        self.content = content()
    }

    func makeNSView(context: Context) -> NSHostingView<PaneRoot> {
        let host = NSHostingView(rootView: PaneRoot(isActive: isActive, content: content))
        host.isHidden = !isActive
        return host
    }

    func updateNSView(_ nsView: NSHostingView<PaneRoot>, context: Context) {
        nsView.isHidden = !isActive
        nsView.rootView = PaneRoot(isActive: isActive, content: content)
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: NSHostingView<PaneRoot>,
        context: Context
    ) -> CGSize? {
        CGSize(
            width: proposal.width ?? nsView.fittingSize.width,
            height: proposal.height ?? nsView.fittingSize.height
        )
    }

    struct PaneRoot: View {
        let isActive: Bool
        let content: Content

        var body: some View {
            content
                .environment(\.isSettingsPaneActive, isActive)
        }
    }
}

/// Root of the settings window: one tab per `SettingsTab`.
struct SettingsView: View {
    @Bindable var selection: SettingsTabSelection
    let dependencies: SettingsDependencies
    /// Tabs whose pane was built in this window. View state, so it is released with the window.
    @State private var visitedTabs: Set<SettingsTab>

    init(selection: SettingsTabSelection, dependencies: SettingsDependencies) {
        self.selection = selection
        self.dependencies = dependencies
        _visitedTabs = State(initialValue: [selection.tab])
    }

    /// A pane is built on its first visit and then kept until the window closes.
    static func isPaneMounted(_ tab: SettingsTab, visited: Set<SettingsTab>, selected: SettingsTab) -> Bool {
        visited.contains(tab) || tab == selected
    }

    /// `visited` plus the tab being left and the tab being shown.
    static func visiting(_ visited: Set<SettingsTab>, from old: SettingsTab, to new: SettingsTab) -> Set<SettingsTab> {
        visited.union([old, new])
    }

    /// VoiceOver name of the tab switcher.
    static let tabPickerLabel = "Bereich"
    static let windowWidth: CGFloat = 760
    static let windowHeight: CGFloat = 540

    var body: some View {
        ZStack {
            ForEach(SettingsTab.allCases) { tab in
                if Self.isPaneMounted(tab, visited: visitedTabs, selected: selection.tab) {
                    SettingsPaneHost(tab: tab, dependencies: dependencies)
                        .equatable()
                        .settingsPaneActivity(tab == selection.tab)
                }
            }
        }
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
        .onChange(of: selection.tab) { old, new in
            let updated = Self.visiting(visitedTabs, from: old, to: new)
            if updated != visitedTabs { visitedTabs = updated }
        }
    }
}

/// Builds one tab's pane. Equal for the same tab: `dependencies` never change during a window's
/// life, so SwiftUI runs this body once per tab and window. Pane inits create their models with
/// `State(initialValue:)`, which evaluates its argument on every init; re-running them on each tab
/// switch would rebuild throwaway models (and LaunchServices lookups) every time.
struct SettingsPaneHost: View, Equatable {
    let tab: SettingsTab
    let dependencies: SettingsDependencies

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.tab == rhs.tab }

    /// Plug-in point for the panes: #50/#103 (general), #51 (permissions), #52/#53/#56 (gestures), #73/#74 (apps), #113 (blocked) and #24 (app menu).
    var body: some View {
        switch tab {
        case .general:
            GeneralSettingsPane(
                settings: dependencies.settings,
                launchAtLogin: dependencies.launchAtLogin,
                startTutorial: dependencies.startTutorial
            )
        case .appearance:
            AppearanceSettingsPane(settings: dependencies.settings)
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
        case .blocked:
            BlockedSettingsPane(
                settings: dependencies.settings,
                picker: dependencies.blockedApplicationPicker,
                currentHost: dependencies.currentSiteHost,
                ownBundleIdentifier: dependencies.ownBundleIdentifier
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
