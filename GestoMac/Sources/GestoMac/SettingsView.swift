import AppKit
import GestoCore
import SwiftUI

/// Models and actions the settings panes need. Built once by `AppDelegate`.
@MainActor
struct SettingsDependencies {
    let status: GestureStatusModel
    let settings: SettingsModel
    /// The trigger section of the General tab: preset picker and recorder (issue #281).
    let gestureTrigger: GestureTriggerSettingsModel
    /// The language section of the General tab (issue #262).
    let language: LanguageSettingsModel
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
    /// Tells the event tap about the drawing field of the gesture dialog.
    let gestureDialog: GestureDialogPresence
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
    /// The opt-in update check shown in the general tab (issue #133).
    let updateCheck: UpdateCheckModel
    /// Delete action and status of the statistics section (issues #214, #215).
    let statistics: StatisticsSettingsModel
    /// Name, version and build shown in the "Über Gesto" tab (issue #235).
    let appVersion: AppVersionDetails
    /// Hands a URL to the default browser; Gesto itself makes no request (issue #235).
    let openURL: @MainActor (URL) -> Void
    /// Opens the release notes window with the whole history (issue #242).
    let showReleaseNotes: @MainActor () -> Void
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
        host.identifier = SettingsView.paneIdentifier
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

/// Root of the settings window: a sidebar with one entry per `SettingsTab` and the selected pane (issue #95).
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

    /// VoiceOver name of the sidebar.
    static let sidebarLabel = "Bereich"
    static let sidebarWidth: CGFloat = 190
    static let windowWidth: CGFloat = 950
    static let windowHeight: CGFloat = 600
    /// Width left for a pane next to the sidebar.
    static var detailWidth: CGFloat { windowWidth - sidebarWidth }
    /// Identifier of each pane's `NSHostingView`, so tests can find them among the split view's own hosting views.
    static let paneIdentifier = NSUserInterfaceItemIdentifier("GestoSettingsPane")

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(SettingsTab.allCases, selection: $selection.sidebarTab) { tab in
                Label(tab.title, systemImage: tab.systemImage)
            }
            .listStyle(.sidebar)
            .accessibilityLabel(Self.sidebarLabel)
            .navigationSplitViewColumnWidth(Self.sidebarWidth)
        } detail: {
            ZStack {
                ForEach(SettingsTab.allCases) { tab in
                    if Self.isPaneMounted(tab, visited: visitedTabs, selected: selection.tab) {
                        SettingsPaneHost(tab: tab, dependencies: dependencies)
                            .equatable()
                            .settingsPaneActivity(tab == selection.tab)
                    }
                }
            }
        }
        .frame(width: Self.windowWidth, height: Self.windowHeight)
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

    /// Plug-in point for the panes: #50/#103 (general), #95 (appearance), #51 (permissions), #52/#53/#56 (gestures), #73/#74 (apps), #113 (blocked), #24 (app menu) and #235 (about).
    var body: some View {
        switch tab {
        case .general:
            GeneralSettingsPane(
                settings: dependencies.settings,
                launchAtLogin: dependencies.launchAtLogin,
                updateCheck: dependencies.updateCheck,
                statistics: dependencies.statistics,
                gestureTrigger: dependencies.gestureTrigger,
                language: dependencies.language,
                startTutorial: dependencies.startTutorial
            )
        case .appearance:
            AppearanceSettingsPane(settings: dependencies.settings)
        case .gestures:
            GesturesSettingsPane(
                settings: dependencies.settings,
                gestureDialog: dependencies.gestureDialog,
                actionMap: dependencies.actionMap,
                capture: dependencies.gestureCapture,
                bundledBundleIdentifiers: dependencies.bundledProfiles().map(\.bundleIdentifier)
            )
        case .apps:
            AppsSettingsPane(
                settings: dependencies.settings,
                gestureDialog: dependencies.gestureDialog,
                actionMap: dependencies.actionMap,
                capture: dependencies.gestureCapture,
                picker: dependencies.profileApplicationPicker,
                bundledProfiles: dependencies.bundledProfiles()
            )
            .padding()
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
        case .searchMenu:
            SearchMenuSettingsPane(settings: dependencies.settings, defaults: dependencies.actionMap)
        case .permissions:
            PermissionsSettingsPane(
                status: dependencies.status,
                openAccessibilitySettings: dependencies.openAccessibilitySettings
            )
        case .about:
            AboutSettingsPane(
                version: dependencies.appVersion,
                openURL: dependencies.openURL,
                showReleaseNotes: dependencies.showReleaseNotes
            )
        }
    }
}
