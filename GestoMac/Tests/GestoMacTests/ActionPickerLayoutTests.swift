import AppKit
import GestoCore
import SwiftUI
import Testing
@testable import Gesto

@MainActor
@Suite("Action picker layout")
struct ActionPickerLayoutTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private let shortcut = UserShortcut(
        id: "s1",
        title: "Neu laden",
        keys: KeyCombination(key: "r", modifiers: [.command, .shift])!
    )!

    private var groups: [GlobalBindingsSettingsModel.ChoiceGroup] {
        GlobalBindingsSettingsModel.choiceGroups(userShortcuts: [shortcut])
    }

    private func row(
        reference: ActionReference?,
        state: GlobalBindingsSettingsModel.Row.State = .standard,
        title: String = "Titel"
    ) -> GlobalBindingsSettingsModel.Row {
        GlobalBindingsSettingsModel.Row(
            gesture: Gesture(.left),
            reference: reference,
            state: state,
            canResetToDefault: false,
            actionTitle: title,
            shortcutText: nil,
            caption: nil,
            switchableAction: nil,
            accessibilityLabel: title
        )
    }

    @Test("sections keep the order and titles of the choice groups")
    func sectionsKeepGroupOrder() {
        let sections = ActionPickerLayout.sections(groups: groups, selection: nil)
        #expect(sections.map(\.id) == groups.map(\.id))
        #expect(sections.map(\.title) == groups.map(\.title))
    }

    @Test("blocks keep the order of the choices inside a group")
    func tilesKeepChoiceOrder() {
        let sections = ActionPickerLayout.sections(groups: groups, selection: nil)
        for (section, group) in zip(sections, groups) {
            #expect(section.tiles.map(\.title) == group.choices.map(\.title))
            #expect(section.tiles.map(\.item) == group.choices.map { .action($0.reference) })
        }
    }

    @Test("exactly the selected choice is marked")
    func selectionMarksExactlyOneBlock() {
        let selection = GlobalBindingsSettingsModel.ActionMenuItem.action(.builtIn(.undo))
        let sections = ActionPickerLayout.sections(groups: groups, selection: selection)
        let selected = sections.flatMap(\.tiles).filter(\.isSelected)
        #expect(selected.count == 1)
        #expect(selected.first?.item == selection)
    }

    @Test("without a selection no block is marked")
    func noSelectionMarksNothing() {
        let sections = ActionPickerLayout.sections(groups: groups, selection: nil)
        #expect(sections.flatMap(\.tiles).allSatisfy { !$0.isSelected })
    }

    @Test("a current choice outside the groups gets its own selected section")
    func currentChoiceHasItsOwnSection() {
        let missing = ActionReference.userShortcut(id: "gone")
        let current = ActionPickerCurrent(reference: missing, title: ActionPresentation.missingShortcutTitle)
        let sections = ActionPickerLayout.sections(groups: groups, selection: .action(missing), current: current)
        let last = try? #require(sections.last)
        #expect(last?.title == ActionPickerLayout.currentSectionTitle)
        #expect(last?.tiles.map(\.isSelected) == [true])
        #expect(last?.tiles.map(\.title) == [ActionPresentation.missingShortcutTitle])
    }

    @Test("Deaktiviert is the last section and selected when the action is off")
    func disabledBlockIsLast() {
        let off = ActionPickerLayout.sections(groups: groups, selection: .disabled, includesDisabled: true)
        #expect(off.last?.title == ActionPickerLayout.statusSectionTitle)
        #expect(off.last?.tiles.map(\.item) == [.disabled])
        #expect(off.last?.tiles.map(\.isSelected) == [true])
        #expect(off.dropLast().flatMap(\.tiles).allSatisfy { !$0.isSelected })

        let on = ActionPickerLayout.sections(groups: groups, selection: .action(.builtIn(.undo)), includesDisabled: true)
        #expect(on.last?.tiles.map(\.isSelected) == [false])
    }

    @Test("no Deaktiviert block unless asked for")
    func noDisabledBlockByDefault() {
        let sections = ActionPickerLayout.sections(groups: groups, selection: nil)
        #expect(!sections.contains { $0.id == "status" })
    }

    @Test("every choice appears exactly once")
    func everyChoiceOnce() {
        let sections = ActionPickerLayout.sections(groups: groups, selection: nil)
        let items = sections.flatMap(\.tiles).map(\.item)
        #expect(items.count == Set(items).count)
        #expect(items.count == groups.flatMap(\.choices).count)
    }

    @Test("current choice of a row: missing shortcut and activate app only")
    func currentChoiceOfARow() {
        let missing = row(reference: .userShortcut(id: "gone"), state: .missingShortcut)
        #expect(ActionPickerLayout.current(for: missing)?.title == ActionPresentation.missingShortcutTitle)

        let app = LauncherApp(bundleIdentifier: "com.apple.finder", name: "Finder")!
        let activate = row(reference: .activateApp(app), title: "App aktivieren: Finder")
        #expect(ActionPickerLayout.current(for: activate)?.title == "App aktivieren: Finder")

        #expect(ActionPickerLayout.current(for: row(reference: .builtIn(.back))) == nil)
        #expect(ActionPickerLayout.current(for: row(reference: nil, state: .removed)) == nil)
    }

    @Test("the popover content lays out with every group")
    func contentLaysOut() {
        let sections = ActionPickerLayout.sections(
            groups: groups,
            selection: .action(.builtIn(.undo)),
            includesDisabled: true
        )
        let view = ActionPickerContent(
            sections: sections,
            footerActions: [ActionPickerFooterAction(title: "App aktivieren…", perform: {})],
            onSelect: { _ in },
            onFooter: { _ in }
        )
        let hosting = NSHostingController(rootView: view)
        hosting.view.layoutSubtreeIfNeeded()
        #expect(hosting.view.fittingSize.width > 0)
        #expect(hosting.view.fittingSize.height > 0)
    }
}
