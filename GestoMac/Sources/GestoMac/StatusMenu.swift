import GestoCore
import SwiftUI

/// Menu-bar icon: `hand.draw` while running, `pause.circle` while paused, `hand.raised.slash`
/// otherwise. The VoiceOver label carries the status because the icon is the only status
/// indicator while the menu is closed.
/// Debug builds draw the symbol in orange (`DebugMenuBarIcon`).
struct StatusMenuIcon: View {
    let model: GestureStatusModel

    var body: some View {
        #if DEBUG
        let symbolName = GestureStatusPresentation.symbolName(for: model.status)
        Group {
            if let image = DebugMenuBarIcon.image(symbolName: symbolName) {
                Image(nsImage: image)
            } else {
                Image(systemName: symbolName)
            }
        }
        .accessibilityLabel(DebugMenuBarIcon.accessibilityLabel(for: model.status))
        #else
        Image(systemName: GestureStatusPresentation.symbolName(for: model.status))
            .accessibilityLabel("Gesto, " + GestureStatusPresentation.text(for: model.status))
        #endif
    }
}

/// Menu content: version, status, pause toggle, update hint, permission hint, settings and quit.
struct StatusMenuContent: View {
    let model: GestureStatusModel
    /// Persisted settings; the pause toggle binds to it.
    @Bindable var settings: SettingsModel
    #if DEBUG
    let recording: StrokeRecordingController
    /// Shows the help bar for the frontmost app (issue #28; manual trigger, works with automatic showing off).
    let showHelpBar: () -> Void
    /// Site detection measurements for manual test #114.
    let siteDiagnostics: SiteDetectionDiagnostics
    /// Opens the Wrapped window with the sample report (issue #217, card check).
    let showWrappedSample: () -> Void
    /// Opens the Wrapped of the current year from the real data, up to today.
    let previewWrappedCurrentYear: () -> Void
    /// Posts a test notification right away (issue #219).
    let sendTestWrappedNotification: () -> Void
    #endif
    /// Opens the Accessibility pane in System Settings.
    let openAccessibilitySettings: () -> Void
    /// Opens Gesto's own settings window.
    let showSettingsWindow: () -> Void
    /// Blocks gestures on the website in the frontmost browser (issue #113).
    let disableCurrentSite: () -> Void
    /// Shows a hint when the opt-in update check found a newer release (issue #133).
    let updateCheck: UpdateCheckModel
    /// The year the Wrapped can be opened for, `nil` when there is none (issue #217).
    let wrappedMenu: WrappedMenuModel
    /// Opens the Wrapped of the given year.
    let openWrapped: (Int) -> Void

    var body: some View {
        Text(AppVersion.menuTitle(for: Bundle.main.infoDictionary))
        Text(GestureStatusPresentation.text(for: model.status))
        Toggle(GeneralSettingsPane.gesturesToggleTitle, isOn: $settings.gesturesEnabled)
        Divider()
        Button(BlockedSettingsModel.statusMenuItemTitle, action: disableCurrentSite)
        if let release = updateCheck.availableUpdate {
            Divider()
            updateEntries(for: release)
        }
        if model.status == .permissionMissing {
            Divider()
            Text(verbatim: GestureStatusPresentation.permissionIntro)
            Text(verbatim: GestureStatusPresentation.permissionPath)
            Button(GestureStatusPresentation.openAccessibilityTitle, action: openAccessibilitySettings)
        }
        #if DEBUG
        Divider()
        StrokeRecordingMenuSection(controller: recording, canStart: model.status == .running)
        Button("Hilfeleiste zeigen", action: showHelpBar)
            .disabled(model.status != .running)
        Divider()
        SiteDetectionMenuSection(diagnostics: siteDiagnostics)
        Button("Wrapped Preview (Sample)", action: showWrappedSample)
        Button("Wrapped Preview (My Data So Far)", action: previewWrappedCurrentYear)
        Button("Send Test Wrapped Notification", action: sendTestWrappedNotification)
        #endif
        if let year = wrappedMenu.availableYear {
            Divider()
            Button(WrappedPresentation.menuTitle(year: year)) { openWrapped(year) }
        }
        Divider()
        Button(GestureStatusPresentation.settingsTitle, action: showSettingsWindow)
            .keyboardShortcut(",")
        Button(GestureStatusPresentation.quitTitle) { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// The entries for an update that was found (issues #133, #196): install it, or open the release page when
    /// installing is not possible, plus the progress or the error of an install. A menu has no room for a status
    /// line next to a button, so the failure is its own line above the entry. What is shown is decided by
    /// `UpdateInstallModel.presentation(for:)`.
    @ViewBuilder
    private func updateEntries(for release: ReleaseInfo) -> some View {
        let install = updateCheck.install
        switch install.presentation(for: release) {
        case .progress(_, _, let canCancel):
            Text(UpdateInstallModel.menuProgressTitle(for: install.state) ?? "")
            Button(UpdateInstallModel.menuCancelTitle) { install.cancel() }
                .disabled(!canCancel)
        case .offer(let canInstall, let failure):
            if let failure {
                Text(failure)
            }
            if canInstall {
                Button(UpdateInstallModel.menuInstallTitle(for: release)) { Task { await install.install(release) } }
            } else {
                Button(UpdateCheckModel.menuTitle(for: release)) { updateCheck.openReleasePage() }
            }
        }
    }
}

#if DEBUG
/// Debug-only menu section for recording test fixtures (issue #8).
struct StrokeRecordingMenuSection: View {
    @Bindable var controller: StrokeRecordingController
    /// Starting needs a running event tap; stopping is always possible.
    let canStart: Bool

    var body: some View {
        Toggle("Mausbahnen aufzeichnen", isOn: $controller.isRecordingRequested)
            .disabled(!canStart && !controller.isRecording)
        if controller.isRecording {
            Text(Self.countText(controller.recordedStrokeCount, isFull: controller.isFull))
        }
    }

    /// "1 Mausbahn aufgezeichnet", "3 Mausbahnen aufgezeichnet", plus " (Maximum erreicht)".
    static func countText(_ count: Int, isFull: Bool) -> String {
        let base = count == 1 ? "1 Mausbahn aufgezeichnet" : "\(count) Mausbahnen aufgezeichnet"
        return isFull ? base + " (Maximum erreicht)" : base
    }
}

/// Debug-only menu section for manual test #114: one line per browser, the
/// `AXManualAccessibility` switch and a reset. Shows no host.
struct SiteDetectionMenuSection: View {
    @Bindable var diagnostics: SiteDetectionDiagnostics

    var body: some View {
        Text(SiteDetectionDiagnostics.headerTitle)
        ForEach(SupportedBrowser.allCases, id: \.self) { browser in
            Text(SiteDetectionDiagnostics.summary(for: browser, diagnostics.statistics(for: browser)))
        }
        Toggle(SiteDetectionDiagnostics.manualAccessibilityToggleTitle, isOn: $diagnostics.isManualAccessibilityEnabled)
        Button(SiteDetectionDiagnostics.resetTitle) { diagnostics.reset() }
    }
}
#endif
