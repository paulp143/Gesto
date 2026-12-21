/// Canonical text of bindings, one line per gesture (issue #272). Pure; used by the interface
/// tests that pin the default bindings and the historical profiles. Fields are tab-separated;
/// gestures are direction raw values separated by spaces. Lines are in `Gesture.precedesInHints` order.
public enum BindingsSnapshot {
    /// "up left"; "" for `Gesture.empty`.
    public static func gestureText(_ gesture: Gesture) -> String {
        gesture.directions.map(\.rawValue).joined(separator: " ")
    }

    /// Modifier names in `ShortcutModifiers.knownNames` order, then `key.jsonName`, joined by "+":
    /// "command+shift+t", "escape".
    public static func keysText(_ keys: KeyCombination) -> String {
        (keys.modifiers.names + [keys.key.jsonName]).joined(separator: "+")
    }

    /// "action\t<raw>" | "system\t<raw>" | "app\t<bundleIdentifier>\t<name>" |
    /// "userShortcut\t<id>" | "profileShortcut\t<title>"
    public static func referenceText(_ reference: ActionReference) -> String {
        switch reference {
        case .builtIn(let action): "action\t\(action.rawValue)"
        case .system(let function): "system\t\(function.rawValue)"
        case .activateApp(let app): "app\t\(app.bundleIdentifier)\t\(app.name)"
        case .userShortcut(let id): "userShortcut\t\(id)"
        case .profileShortcut(let title): "profileShortcut\t\(title)"
        }
    }

    /// "action\t<raw>" | "system\t<raw>" | "app\t<bundleIdentifier>\t<name>" | "shortcut\t<title>\t<keysText>"
    public static func actionText(_ action: BoundAction) -> String {
        switch action {
        case .builtIn(let builtIn): "action\t\(builtIn.rawValue)"
        case .system(let function): "system\t\(function.rawValue)"
        case .activateApp(let app): "app\t\(app.bundleIdentifier)\t\(app.name)"
        case .custom(let custom): "shortcut\t\(custom.title)\t\(keysText(custom.keys))"
        }
    }

    /// "<gesture>\t<referenceText>" for every entry of `map.allReferences`, in hint order.
    public static func lines(for map: ActionMap) -> [String] {
        map.allReferences
            .sorted { Gesture.precedesInHints($0.key, $1.key) }
            .map { "\(gestureText($0.key))\t\(referenceText($0.value))" }
    }

    /// Active bindings "<gesture>\t<actionText>", then templates "<gesture>\ttemplate\t<actionText>",
    /// then unbound gestures "<gesture>\tunbound"; each group in hint order. Then the function menu
    /// "menu\t<title>\t<icon or ->\t<keysText>" per entry, or "menu\tempty" for an explicit empty menu (issue #319).
    /// A profile without a menu section adds no line.
    public static func lines(for profile: ActionProfile) -> [String] {
        let active = profile.bindings.actions
            .sorted { Gesture.precedesInHints($0.key, $1.key) }
            .map { "\(gestureText($0.key))\t\(actionText($0.value))" }
        let templates = profile.templates.actions
            .sorted { Gesture.precedesInHints($0.key, $1.key) }
            .map { "\(gestureText($0.key))\ttemplate\t\(actionText($0.value))" }
        let unbound = profile.unbound
            .sorted(by: Gesture.precedesInHints)
            .map { "\(gestureText($0))\tunbound" }
        let menu: [String]
        if let entries = profile.menu {
            menu = entries.isEmpty
                ? ["menu\tempty"]
                : entries.map { "menu\t\($0.title)\t\($0.icon ?? "-")\t\(keysText($0.keys))" }
        } else {
            menu = []
        }
        return active + templates + unbound + menu
    }
}
