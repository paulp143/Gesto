/// The platform a trigger is checked against (issue #281).
public enum TriggerPlatform: Sendable {
    case macOS
    case linux
}

/// A warning about a trigger that clashes with system or app gestures (issue #281). Warnings never block a trigger.
public enum TriggerConflict: Sendable, Equatable {
    /// ⌃ + left click is a right click on macOS: the context menu opens without a stroke.
    case controlClickIsSecondaryClick
    /// Modifiers that select items or open links on click: ⇧ and ⌘ on macOS, ⇧ and ⌃ on Linux.
    case selectionModifier
    /// Alt or Super with a left drag moves windows on many Linux desktops.
    case windowManagerDrag
    /// Super alone opens the activities overview on GNOME.
    case desktopOverviewKey
    /// The key is needed for typing; it is replayed only on release and its repeats are lost.
    case typingKey
    /// One modifier is pressed often while typing and can start a stroke by accident.
    case singleModifier
}

public enum TriggerConflicts {
    /// The warnings for `trigger` on `platform`, in the order of the rules above. `isTypingKey` tells whether a
    /// key code is needed for typing (the platform decides this from its keyboard layout).
    public static func conflicts(
        for trigger: GestureTrigger,
        on platform: TriggerPlatform,
        isTypingKey: (UInt16) -> Bool
    ) -> [TriggerConflict] {
        var result: [TriggerConflict] = []
        let modifiers = trigger.modifiers
        if trigger.button == .primary {
            if platform == .macOS, modifiers == [.control] {
                result.append(.controlClickIsSecondaryClick)
            }
            let selection: PointerModifiers = platform == .macOS ? [.shift, .command] : [.shift, .control]
            if !modifiers.isDisjoint(with: selection) {
                result.append(.selectionModifier)
            }
            if platform == .linux, !modifiers.isDisjoint(with: [.option, .command]) {
                result.append(.windowManagerDrag)
            }
        }
        if platform == .linux, case .modifiers = trigger.input, modifiers == [.command] {
            result.append(.desktopOverviewKey)
        }
        if case .key(let key) = trigger.input, modifiers.isDisjoint(with: [.command, .control]), isTypingKey(key.code) {
            result.append(.typingKey)
        }
        if case .modifiers = trigger.input, modifiers.rawValue.nonzeroBitCount == 1 {
            result.append(.singleModifier)
        }
        return result
    }
}
