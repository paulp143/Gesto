import GestoCore
import Testing

@Suite("GestureOverview")
struct GestureOverviewTests {
    private var defaultSections: [GestureOverviewSection] {
        GestureOverview.sections(global: .globalDefaults, planned: PlannedAction.catalog)
    }

    @Test("default sections")
    func defaultSectionsAreGlobalAndPlanned() {
        #expect(defaultSections.map(\.id) == ["global", "planned"])
        #expect(defaultSections.map(\.title) == ["Global", "Geplant"])
    }

    @Test("global rows follow the action order")
    func globalRowsFollowActionOrder() {
        let rows = defaultSections[0].rows
        // Close window and hide app have no default gesture, so they have no row (hide app lost ↓→ to the search menu, #229).
        #expect(rows.map(\.action) == GestureAction.allCases.filter { $0 != .closeWindow && $0 != .hideApp })
        #expect(rows.count == ActionMap.globalDefaults.bindings.count)
    }

    @Test("forward row follows back with its shortcut")
    func forwardRowFollowsBack() {
        let rows = defaultSections[0].rows
        #expect(rows.map(\.action).prefix(2) == [.back, .forward])
        let forward = rows.first { $0.action == .forward }
        #expect(forward?.id == "global.right")
        #expect(forward?.shortcutText == "⌘] / ⌘Ä")
        #expect(forward?.accessibilityLabel == "Vorwärts, Geste nach rechts, Kürzel ⌘] / ⌘Ä")
    }

    @Test("global rows cover every binding")
    func globalRowsCoverEveryBinding() {
        let rows = defaultSections[0].rows
        #expect(rows.count == ActionMap.globalDefaults.bindings.count)
        for row in rows {
            guard case .bound(let gesture, let action) = row.kind else {
                Issue.record("Global row \(row.id) is not bound")
                continue
            }
            #expect(ActionMap.globalDefaults.action(for: gesture) == action)
        }
    }

    @Test("shortcut text comes from ActionShortcut")
    func shortcutTextComesFromActionShortcut() {
        for row in defaultSections[0].rows {
            let action = row.action
            #expect(action != nil)
            if let action {
                #expect(row.shortcutText == ActionShortcut.shortcut(for: action)?.displayText)
            }
        }
    }

    @Test("a new binding appears without UI change")
    func newBindingAppearsWithoutUIChange() {
        let rows = GestureOverview.rows(for: ActionMap([Gesture(.down, .left): .undo]), sectionID: "global")
        #expect(rows.count == 1)
        #expect(rows.first?.gestureSymbols == "↓←")
        #expect(rows.first?.actionTitle == "Rückgängig")
        #expect(rows.first?.id == "global.down-left")
    }

    @Test("two gestures for one action give two rows")
    func twoGesturesForOneActionGiveTwoRows() {
        let map = ActionMap([Gesture(.left, .down): .undo, Gesture(.down): .undo])
        let rows = GestureOverview.rows(for: map, sectionID: "global")
        #expect(rows.map(\.gestureSymbols) == ["←↓", "↓"])
        #expect(Set(rows.map(\.id)).count == 2)
        #expect(rows.allSatisfy { $0.action == .undo })
    }

    @Test("an empty map shows the empty text")
    func emptyMapShowsEmptyText() {
        let sections = GestureOverview.sections(global: ActionMap(), planned: [])
        #expect(sections.map(\.id) == ["global"])
        #expect(sections[0].rows.isEmpty)
        #expect(sections[0].emptyText == "Keine Gesten zugeordnet.")
    }

    @Test("an empty catalog omits the planned section")
    func emptyCatalogOmitsPlannedSection() {
        #expect(GestureOverview.sections(global: .globalDefaults, planned: []).map(\.id) == ["global"])
    }

    @Test("plannedSection returns nil for empty and the planned section otherwise")
    func plannedSection() {
        #expect(GestureOverview.plannedSection([]) == nil)
        #expect(GestureOverview.plannedSection(PlannedAction.catalog) == defaultSections[1])
    }

    @Test("planned rows have no gesture and no switch")
    func plannedRowsHaveNoGestureAndNoSwitch() {
        let rows = defaultSections[1].rows
        #expect(rows.count == PlannedAction.catalog.count)
        #expect(rows.allSatisfy { $0.kind == .planned && $0.action == nil && $0.gestureSymbols.isEmpty })
        #expect(rows.allSatisfy { $0.id.hasPrefix("planned.") })
    }

    @Test("accessibility labels")
    func accessibilityLabels() {
        let global = defaultSections[0].rows
        #expect(global.first { $0.action == .undo }?.accessibilityLabel == "Rückgängig, Geste nach oben, nach links, Kürzel ⌘Z")
        let save = GestureOverview.row(for: PlannedAction(id: "save", title: "Speichern", shortcutText: "⌘S"))
        #expect(save.accessibilityLabel == "Speichern, ⌘S, geplant, noch keine Geste")
        let media = GestureOverview.row(for: PlannedAction(id: "mediaPlayPause", title: "Wiedergabe/Pause", shortcutText: nil))
        #expect(media.accessibilityLabel == "Wiedergabe/Pause, geplant, noch keine Geste")
    }

    @Test("row ids are unique across sections")
    func rowIDsAreUniqueAcrossSections() {
        let ids = defaultSections.flatMap(\.rows).map(\.id)
        #expect(Set(ids).count == ids.count)
    }
}
