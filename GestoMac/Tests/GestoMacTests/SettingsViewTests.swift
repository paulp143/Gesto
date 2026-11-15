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
            let view = SettingsView(selection: selection, dependencies: deps)
            let hosting = NSHostingController(rootView: view)
            hosting.view.frame = CGRect(x: 0, y: 0, width: SettingsView.windowWidth, height: SettingsView.windowHeight)
            hosting.view.layoutSubtreeIfNeeded()

            selection.tab = .gestures
            hosting.view.layoutSubtreeIfNeeded()
        }

        RunLoop.main.run(until: .now)
        #expect(weakPicker == nil)
    }
}
