import Foundation

/// Factory state of a bundled profile: the base its stored diff applies to (issue #74).
/// Built once per load; never per gesture.
public struct BundledProfileBase: Sendable, Equatable {
    public let profile: ActionProfile
    /// Default reference per gesture: `.custom(c)` → `.profileShortcut(title: c.title)`.
    public let references: [Gesture: ActionReference]
    /// Template references (issue #79): gesture → reference, disjoint from `references`.
    /// Not effective until the user activates one (stored as `.bound(reference)`).
    public let templateReferences: [Gesture: ActionReference]
    /// The profile's shortcuts by title. On a repeated title the first gesture in hint order wins (active first, then templates).
    public let shortcuts: [String: CustomAction]
    /// Distinct shortcut titles in hint order of their first gesture (active first, then templates; action picker).
    public let shortcutTitles: [String]
    /// An own profile marked as a browser (1.7.0): its base is the browser template, and its stored entry holds
    /// only the user's own gestures. Such a base is never a factory default: reset, delete and switch-off skip it.
    public let isOwnProfile: Bool
    public var bundleIdentifier: String { profile.bundleIdentifier }
    /// Lowercased bundle identifier.
    public var key: String { profile.bundleIdentifier.lowercased() }

    public init(_ profile: ActionProfile, isOwnProfile: Bool = false) {
        self.profile = profile
        self.isOwnProfile = isOwnProfile
        let sortedGestures = profile.bindings.actions.keys.sorted { Gesture.precedesInHints($0, $1) }
        var refs: [Gesture: ActionReference] = [:]
        var templateRefs: [Gesture: ActionReference] = [:]
        var scs: [String: CustomAction] = [:]
        var titles: [String] = []

        for gesture in sortedGestures {
            guard let action = profile.bindings.action(for: gesture) else { continue }
            refs[gesture] = Self.reference(for: action)
            if case .custom(let custom) = action {
                if scs[custom.title] == nil {
                    scs[custom.title] = custom
                    titles.append(custom.title)
                }
            }
        }

        let sortedTemplates = profile.templates.actions.keys.sorted { Gesture.precedesInHints($0, $1) }
        for gesture in sortedTemplates {
            guard refs[gesture] == nil, let action = profile.templates.action(for: gesture) else { continue }
            templateRefs[gesture] = Self.reference(for: action)
            if case .custom(let custom) = action, scs[custom.title] == nil {
                scs[custom.title] = custom
                titles.append(custom.title)
            }
        }

        self.references = refs
        self.templateReferences = templateRefs
        self.shortcuts = scs
        self.shortcutTitles = titles
    }

    /// `.builtIn(a)` → `.builtIn(a)`, `.system(f)` → `.system(f)`, `.custom(c)` → `.profileShortcut(title: c.title)`.
    public static func reference(for action: BoundAction) -> ActionReference {
        switch action {
        case .builtIn(let a):
            return .builtIn(a)
        case .system(let f):
            return .system(f)
        case .custom(let c):
            return .profileShortcut(title: c.title)
        case .activateApp(let app):
            return .activateApp(app)
        }
    }
}
