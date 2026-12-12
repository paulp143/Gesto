import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("Settings view")
struct SettingsViewTests {
    init() {
        _ = NSApplication.shared
    }

    @Test func mountsSelectedTabBeforeVisit() {
        #expect(SettingsView.isPaneMounted(.apps, visited: [.general], selected: .apps))
    }

    @Test func keepsVisitedTabsMounted() {
        let visited: Set<SettingsTab> = [.general, .apps]
        let selected: SettingsTab = .gestures
        #expect(SettingsView.isPaneMounted(.general, visited: visited, selected: selected))
        #expect(SettingsView.isPaneMounted(.apps, visited: visited, selected: selected))
        #expect(SettingsView.isPaneMounted(.gestures, visited: visited, selected: selected))
        #expect(!SettingsView.isPaneMounted(.appMenu, visited: visited, selected: selected))
        #expect(!SettingsView.isPaneMounted(.permissions, visited: visited, selected: selected))
    }

    @Test func doesNotBuildUnvisitedTabs() {
        let visited: Set<SettingsTab> = [.general]
        let selected: SettingsTab = .general
        #expect(SettingsView.isPaneMounted(.general, visited: visited, selected: selected))
        #expect(!SettingsView.isPaneMounted(.gestures, visited: visited, selected: selected))
        #expect(!SettingsView.isPaneMounted(.apps, visited: visited, selected: selected))
        #expect(!SettingsView.isPaneMounted(.appMenu, visited: visited, selected: selected))
        #expect(!SettingsView.isPaneMounted(.permissions, visited: visited, selected: selected))
    }

    @Test func visitingAddsOldAndNewTab() {
        let updated = SettingsView.visiting([.general], from: .general, to: .apps)
        #expect(updated == [.general, .apps])
        let second = SettingsView.visiting(updated, from: .apps, to: .apps)
        #expect(second == [.general, .apps])
    }

    @Test func paneHostEqualityDependsOnTabOnly() {
        let host1 = SettingsPaneHost(tab: .apps, dependencies: makeTestSettingsDependencies())
        let host2 = SettingsPaneHost(tab: .apps, dependencies: makeTestSettingsDependencies())
        let host3 = SettingsPaneHost(tab: .gestures, dependencies: makeTestSettingsDependencies())
        #expect(host1 == host2)
        #expect(host1 != host3)
    }

    @Test func laysOutAfterVisitingEveryTab() {
        let selection = SettingsTabSelection()
        let deps = makeTestSettingsDependencies()
        let view = SettingsView(selection: selection, dependencies: deps)
        let hosting = NSHostingController(rootView: view)
        hosting.view.frame = CGRect(x: 0, y: 0, width: SettingsView.windowWidth, height: SettingsView.windowHeight)

        for tab in SettingsTab.allCases {
            selection.tab = tab
            hosting.view.layoutSubtreeIfNeeded()
        }

        let fitting = hosting.view.fittingSize
        #expect(fitting.width > 0)
        #expect(fitting.height > 0)
    }

    @Test func aboutTabMakesNoUpdateRequest() async {
        // The update check is switched on, so any request the About tab made would reach the transport. Every tab
        // except "Allgemein" is shown (it is the one that owns the update check), the main actor gets time to run
        // any work they started, and a control at the end proves that this transport counts requests at all.
        let transport = FakeReleaseFeedTransport(result: .success(releaseResponse(tag: "v9.9.9")))
        let updateCheck = UpdateCheckModel(
            controller: UpdateCheckController(
                currentVersion: ReleaseVersion(major: 1, minor: 0, patch: 0),
                transport: transport,
                isEnabled: { true }
            ),
            install: makeTestInstallModel(),
            openURL: { _ in }
        )
        let opened = OpenedURLs()
        let deps = makeTestSettingsDependencies(updateCheck: updateCheck, openURL: { opened.record($0) })
        let selection = SettingsTabSelection()
        selection.tab = .about
        let hosting = NSHostingController(rootView: SettingsView(selection: selection, dependencies: deps))
        hosting.view.frame = CGRect(x: 0, y: 0, width: SettingsView.windowWidth, height: SettingsView.windowHeight)
        hosting.view.layoutSubtreeIfNeeded()

        let pane = AboutSettingsPane(version: deps.appVersion, openURL: deps.openURL, showReleaseNotes: deps.showReleaseNotes)
        pane.reportBug()
        pane.reportSecurityProblem()
        pane.openRepository()

        for tab in SettingsTab.allCases where tab != .general {
            selection.tab = tab
            hosting.view.layoutSubtreeIfNeeded()
        }
        // Lets work that the panes started asynchronously reach the transport, if there were any.
        for _ in 0..<50 { await Task.yield() }

        #expect(await transport.fetchCount == 0)
        #expect(opened.urls.count == 3)
        #expect(opened.urls.allSatisfy { $0.host == "github.com" })

        // Control: the same transport does count a real check, so the zero above is not vacuous.
        await updateCheck.checkNow()
        #expect(await transport.fetchCount == 1)
    }

    @Test func closingReleasesVisitedPaneModels() {
        weak var weakPicker: FakeApplicationPicker?
        weak var weakHosting: NSHostingController<SettingsView>?
        autoreleasepool {
            let picker = FakeApplicationPicker()
            weakPicker = picker
            let deps = makeTestSettingsDependencies(profileApplicationPicker: picker)
            let selection = SettingsTabSelection()
            selection.tab = .apps
            // Built like the app builds it (sizing and toolbar bridging), so the test sees the same teardown.
            let hosting = AppKitSettingsWindow.makeHostingController(selection: selection, dependencies: deps)
            weakHosting = hosting
            // Hosted in a window like the app does; a bare hosting controller keeps the split view alive.
            // A plain NSWindow, not AppKitSettingsWindow: that one claims the frame autosave name, which
            // SettingsWindowTests relies on.
            let window = NSWindow(contentViewController: hosting)
            window.isReleasedWhenClosed = false
            hosting.view.frame = CGRect(x: 0, y: 0, width: SettingsView.windowWidth, height: SettingsView.windowHeight)
            hosting.view.layoutSubtreeIfNeeded()
            #expect(hostViewCount(in: hosting.view) == 1)

            selection.tab = .gestures
            // The second pane is mounted in a later run-loop turn on some systems (macOS 15).
            settle(hosting.view) { hostViewCount(in: hosting.view) == 2 }
            #expect(hostViewCount(in: hosting.view) == 2)
            window.close()
        }

        // macOS 15 tears the split view down in a later run-loop turn, so wait instead of turning once.
        runMainLoop { weakPicker == nil && weakHosting == nil }
        // A living hosting controller points at AppKit; a freed controller with a living picker at SwiftUI.
        #expect(weakHosting == nil)
        #expect(weakPicker == nil)
    }

    @Test func switchingBetweenVisitedTabsDoesNotRebuildHostBody() {
        var bundledProfilesCalls = 0
        let deps = makeTestSettingsDependencies(bundledProfiles: {
            bundledProfilesCalls += 1
            return []
        })
        let selection = SettingsTabSelection()
        selection.tab = .apps
        let hosting = NSHostingController(rootView: SettingsView(selection: selection, dependencies: deps))
        hosting.view.frame = CGRect(x: 0, y: 0, width: SettingsView.windowWidth, height: SettingsView.windowHeight)
        hosting.view.layoutSubtreeIfNeeded()
        #expect(bundledProfilesCalls == 1)

        selection.tab = .gestures
        // SwiftUI applies the selection change in a later run-loop turn on some systems (macOS 15).
        settle(hosting.view) { bundledProfilesCalls >= 2 }
        #expect(bundledProfilesCalls == 2)

        // Returning to already-visited tabs must not re-evaluate SettingsPaneHost.body.
        selection.tab = .apps
        settle(hosting.view, until: { false }, timeout: Self.quietPeriod)
        selection.tab = .gestures
        settle(hosting.view, until: { false }, timeout: Self.quietPeriod)
        #expect(bundledProfilesCalls == 2)
    }

    @Test func inactivePaneIsHiddenInAppKitHierarchy() {
        let deps = makeTestSettingsDependencies()
        let selection = SettingsTabSelection()
        selection.tab = .general
        let hosting = NSHostingController(rootView: SettingsView(selection: selection, dependencies: deps))
        hosting.view.frame = CGRect(x: 0, y: 0, width: SettingsView.windowWidth, height: SettingsView.windowHeight)
        hosting.view.layoutSubtreeIfNeeded()

        let initialHosts = descendantViews(of: hosting.view).filter {
            $0.identifier == SettingsView.paneIdentifier
        }
        #expect(initialHosts.count == 1)
        #expect(initialHosts.allSatisfy { !$0.isHidden })

        selection.tab = .permissions
        // The second pane is mounted in a later run-loop turn on some systems (macOS 15).
        settle(hosting.view) { hostViewCount(in: hosting.view) == 2 }

        let hostsAfterSwitch = descendantViews(of: hosting.view).filter {
            $0.identifier == SettingsView.paneIdentifier
        }
        #expect(hostsAfterSwitch.count == 2)
        #expect(hostsAfterSwitch.filter(\.isHidden).count == 1)
        #expect(hostsAfterSwitch.filter { !$0.isHidden }.count == 1)
    }

    @Test("the detail width is the window width minus the sidebar")
    func detailWidthLeavesRoomBesideSidebar() {
        // Pinned to the layout budget: the apps pane and the grid are sized for this width.
        #expect(SettingsView.detailWidth == 760)
    }

    /// Longest wait for a SwiftUI update to reach the AppKit hierarchy.
    private static let settleTimeout: TimeInterval = 5
    /// How long a "nothing may happen" check lets the run loop turn before it asserts.
    private static let quietPeriod: TimeInterval = 0.2

    /// Lets the main run loop turn and re-lays out `view` until `condition` holds or `timeout` passes.
    /// Returns immediately once the condition holds, so a system that updates synchronously pays nothing.
    private func settle(
        _ view: NSView,
        until condition: () -> Bool,
        timeout: TimeInterval = SettingsViewTests.settleTimeout
    ) {
        let deadline = Date(timeIntervalSinceNow: timeout)
        view.layoutSubtreeIfNeeded()
        while !condition(), Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            view.layoutSubtreeIfNeeded()
        }
    }

    /// Lets the main run loop turn until `condition` holds or `timeout` passes, without laying out a view.
    private func runMainLoop(
        until condition: () -> Bool,
        timeout: TimeInterval = SettingsViewTests.settleTimeout
    ) {
        let deadline = Date(timeIntervalSinceNow: timeout)
        while !condition(), Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
    }

    private func runMainLoop(_ condition: () -> Bool) {
        runMainLoop(until: condition)
    }

    private func settle(_ view: NSView, _ condition: () -> Bool) {
        settle(view, until: condition)
    }

    private func hostViewCount(in root: NSView) -> Int {
        descendantViews(of: root).filter {
            $0.identifier == SettingsView.paneIdentifier
        }.count
    }

    private func descendantViews(of root: NSView) -> [NSView] {
        root.subviews + root.subviews.flatMap { descendantViews(of: $0) }
    }
}
