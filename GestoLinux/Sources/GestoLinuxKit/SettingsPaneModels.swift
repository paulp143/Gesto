import GestoAgentProtocol
import GestoCore

/// One row of the "Gesten" tab (issue #172): a global gesture and what it does.
public struct GestureRow: Equatable, Sendable {
    public let gesture: Gesture
    public let arrows: String
    public let title: String
    /// The built-in action behind the gesture; `nil` for system functions and user shortcuts, which have
    /// no on/off switch.
    public let action: GestureAction?
    /// `false` if the user switched the action off. Always `true` without a switchable action.
    public let isEnabled: Bool
    /// `true` if the binding differs from the Linux default (a changed, added or removed gesture).
    public let isChanged: Bool
    public let state: State
    /// How the row differs from the default, e.g. "entfernt – Standard: Zurück"; `nil` for a default row.
    public let caption: String?
    /// The default comes back, or an added gesture disappears.
    public let canReset: Bool
    public let canRemove: Bool

    public enum State: Equatable, Sendable {
        case active
        /// A default the user removed; the title is the one of the default.
        case removed
        /// Inactive template of a bundled profile.
        case template
        /// The settings file cannot store a change of this row.
        case unavailable
    }
}

/// The rows of the "Gesten" tab.
public enum GesturesPaneModel {
    /// Placeholder of the search field and the text for an empty result (issue #177). Equal to macOS.
    public static var searchPlaceholder: String {
        Localization.text(
            de: "Gesten suchen (z. B. ↓→, rechts, Zurück)",
            en: "Search gestures (e.g. ↓→, right, Back)"
        )
    }
    public static var noResultsText: String {
        Localization.text(
            de: "Keine passenden Gesten",
            en: "No matching gestures"
        )
    }

    /// `rows(_:defaults:)` without the rows `query` rules out, in the same order (issue #177). An empty query
    /// keeps every row.
    public static func rows(_ settings: GestoSettings, defaults: ActionMap, matching query: GestureSearchQuery) -> [GestureRow] {
        let all = rows(settings, defaults: defaults)
        guard !query.isEmpty else { return all }
        return all.filter { query.matches(gesture: $0.gesture, actionTitle: $0.title) }
    }

    /// Every global binding in hint order, a removed default included so that it can be restored. Left out:
    /// bindings Linux cannot perform, for example one the settings file got from a Mac, so the list never offers
    /// a gesture that does nothing.
    public static func rows(_ settings: GestoSettings, defaults: ActionMap) -> [GestureRow] {
        GestureScope.globalRows(settings, defaults: defaults)
    }
}

/// One profile in the "Apps" tab.
public struct AppProfileRow: Equatable, Sendable {
    public let identifier: String
    public let isEnabled: Bool
    /// `true` if the user switched the profile off or changed one of its gestures.
    public let hasChanges: Bool
    /// The gestures the profile has right now, in hint order.
    public let entries: [HelpBarRow]
}

/// The rows of the "Apps" tab.
public enum AppsPaneModel {
    /// One row per profile, in the order of `bases`. Templates (inactive entries) and removed gestures
    /// are not listed.
    public static func rows(_ settings: GestoSettings, bases: [BundledProfileBase]) -> [AppProfileRow] {
        bases.map { base in
            let entries = settings.bundledProfileEntries(base).compactMap { entry -> HelpBarRow? in
                guard let reference = entry.reference,
                      let bound = settings.boundAction(for: reference, base: base) else { return nil }
                return HelpBarRow(
                    arrows: LinuxActionPresentation.arrows(entry.gesture),
                    label: LinuxActionPresentation.title(for: bound)
                )
            }
            return AppProfileRow(
                identifier: base.bundleIdentifier,
                isEnabled: settings.isBundledProfileEnabled(base),
                hasChanges: settings.bundledProfileHasChanges(base),
                entries: entries
            )
        }
    }
}

/// Building a gesture with direction buttons instead of drawing it (issue #172: no recording in v1).
public enum GestureEntry {
    /// Appends `direction` unless it repeats the last one (the recognizer merges repeats, so such a gesture
    /// could never be drawn) or `maximum` directions are reached.
    public static func appending(_ direction: Direction, to gesture: Gesture, maximum: Int) -> Gesture {
        guard gesture.directions.count < maximum, gesture.directions.last != direction else { return gesture }
        return Gesture(gesture.directions + [direction])
    }

    /// The gesture without its last direction; empty stays empty.
    public static func removingLast(from gesture: Gesture) -> Gesture {
        Gesture(Array(gesture.directions.dropLast()))
    }
}
