import GestoCore

/// One row of the gesture overview (issues #52, #56). Pure presentation data without SwiftUI,
/// so a later reskin (Liquid Glass, Phase 7) replaces only the view. Contains no on/off state;
/// the view reads it live from `SettingsModel`.
struct GestureOverviewRow: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// A bound gesture; its switch toggles `action` (issue #53).
        case bound(gesture: Gesture, action: GestureAction)
        /// A planned action without gesture and switch.
        case planned
    }

    /// Unique across all sections, e.g. "global.up-left" or "planned.save".
    let id: String
    let kind: Kind
    /// Arrow notation for the badge, e.g. "↑←". Empty for planned rows.
    let gestureSymbols: String
    let actionTitle: String
    let shortcutText: String?
    /// Complete VoiceOver label of the row.
    let accessibilityLabel: String

    /// The switchable action, `nil` for planned rows.
    var action: GestureAction? {
        switch kind {
        case .bound(_, let action): action
        case .planned: nil
        }
    }
}

/// A group of rows: "Global", "Geplant", later one group per app profile (Phase 2).
struct GestureOverviewSection: Identifiable, Equatable, Sendable {
    /// "global", "planned"; app profiles later "profile.<bundle ID>".
    let id: String
    let title: String
    /// Explanation under the group, or `nil`.
    let footer: String?
    let rows: [GestureOverviewRow]
    /// Shown instead of the rows when `rows` is empty.
    let emptyText: String
}

/// Builds the overview from the bindings and the planned-action catalog. Cheap (a few rows);
/// runs when the pane is created, never on the gesture hot path.
enum GestureOverview {
    static let globalSectionID = "global"
    static let plannedSectionID = "planned"
    static let globalTitle = "Global"
    static var plannedTitle: String { Localization.text(de: "Geplant", en: "Planned") }
    static var plannedCaption: String {
        Localization.text(
            de: "Geplant – noch keine Geste",
            en: "Planned – no gesture yet"
        )
    }
    static var plannedFooter: String {
        Localization.text(
            de: "Diese Aktionen folgen in einer späteren Version und haben noch keine Geste.",
            en: "These actions follow in a later version and have no gesture yet."
        )
    }
    static var emptyGlobalText: String {
        Localization.text(
            de: "Keine Gesten zugeordnet.",
            en: "No gestures assigned."
        )
    }

    /// "Geplant", or `nil` if `planned` is empty. Same section `sections(global:planned:)` appends.
    static func plannedSection(_ planned: [PlannedAction]) -> GestureOverviewSection? {
        guard !planned.isEmpty else { return nil }
        return GestureOverviewSection(
            id: plannedSectionID,
            title: plannedTitle,
            footer: plannedFooter,
            rows: planned.map(row(for:)),
            emptyText: ""
        )
    }

    /// "Global" always (with `emptyGlobalText` if the map is empty); "Geplant" only if
    /// `planned` is not empty. Phase 2 appends one section per app profile via `rows(for:sectionID:)`.
    static func sections(global: ActionMap, planned: [PlannedAction]) -> [GestureOverviewSection] {
        var sections = [
            GestureOverviewSection(
                id: globalSectionID,
                title: globalTitle,
                footer: nil,
                rows: rows(for: global, sectionID: globalSectionID),
                emptyText: emptyGlobalText
            ),
        ]
        if let planned = plannedSection(planned) {
            sections.append(planned)
        }
        return sections
    }

    /// One row per binding, sorted by `GestureAction.allCases` order, then by arrow notation.
    /// Row id: "<sectionID>.<direction raw values joined by '-'>".
    static func rows(for map: ActionMap, sectionID: String) -> [GestureOverviewRow] {
        let order = Dictionary(uniqueKeysWithValues: GestureAction.allCases.enumerated().map { ($1, $0) })
        let sorted = map.bindings.sorted { lhs, rhs in
            let left = order[lhs.value] ?? Int.max
            let right = order[rhs.value] ?? Int.max
            return left != right ? left < right : lhs.key.description < rhs.key.description
        }
        return sorted.map { gesture, action in
            let title = ActionPresentation.title(for: action)
            let shortcut = ActionShortcut.shortcut(for: action)?.displayText
            var label = Localization.text(de: "\(title), Geste \(GesturePresentation.accessibilityLabel(for: gesture))", en: "\(title), gesture \(GesturePresentation.accessibilityLabel(for: gesture))")
            if let shortcut {
                label += Localization.text(de: ", Kürzel \(shortcut)", en: ", shortcut \(shortcut)")
            }
            return GestureOverviewRow(
                id: "\(sectionID).\(gesture.directions.map(\.rawValue).joined(separator: "-"))",
                kind: .bound(gesture: gesture, action: action),
                gestureSymbols: gesture.description,
                actionTitle: title,
                shortcutText: shortcut,
                accessibilityLabel: label
            )
        }
    }

    /// id "planned.<id>", empty symbols, label "<title>, <shortcut>, geplant, noch keine Geste"
    /// (the shortcut part is left out if `nil`).
    static func row(for planned: PlannedAction) -> GestureOverviewRow {
        var label = planned.title
        if let shortcut = planned.shortcutText {
            label += ", \(shortcut)"
        }
        label += Localization.text(de: ", geplant, noch keine Geste", en: ", planned, no gesture yet")
        return GestureOverviewRow(
            id: "\(plannedSectionID).\(planned.id)",
            kind: .planned,
            gestureSymbols: "",
            actionTitle: planned.title,
            shortcutText: planned.shortcutText,
            accessibilityLabel: label
        )
    }
}
