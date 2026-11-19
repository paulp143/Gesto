import AppKit
import GestoCore
import SwiftUI
import Testing
@testable import Gesto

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

    @Test func closingReleasesVisitedPaneModels() {
        weak var weakPicker: FakeApplicationPicker?
        autoreleasepool {
            let picker = FakeApplicationPicker()
            weakPicker = picker
            let deps = makeTestSettingsDependencies(profileApplicationPicker: picker)
            let selection = SettingsTabSelection()
            selection.tab = .apps
            let hosting = NSHostingController(rootView: SettingsView(selection: selection, dependencies: deps))
            // Hosted in a window like the app does; a bare hosting controller keeps the split view alive.
            let window = NSWindow(contentViewController: hosting)
            window.isReleasedWhenClosed = false
            hosting.view.frame = CGRect(x: 0, y: 0, width: SettingsView.windowWidth, height: SettingsView.windowHeight)
            hosting.view.layoutSubtreeIfNeeded()

            selection.tab = .gestures
            hosting.view.layoutSubtreeIfNeeded()
            window.close()
        }

        RunLoop.main.run(until: .now)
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
