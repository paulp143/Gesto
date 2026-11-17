import Foundation

/// Storable identity of an action a gesture can be bound to (issue #72).
public enum ActionReference: Hashable, Sendable {
    case builtIn(GestureAction)
    case system(SystemFunction)
    /// A user shortcut from `GestoSettings.userShortcuts`, by its id.
    case userShortcut(id: String)
    /// A shortcut of a bundled profile by its title (issue #74). Resolves only against that
    /// profile's `BundledProfileBase`; elsewhere it is unknown, like a missing user shortcut.
    case profileShortcut(title: String)
    /// Brings an app to the front or starts it (issue #80). Resolved by bundle id at perform time.
    case activateApp(LauncherApp)
}

extension ActionReference {
    /// `true` if both activate the same app (bundle ids equal, case-insensitive); names may differ.
    public func activatesSameApp(as other: ActionReference?) -> Bool {
        guard case .activateApp(let a) = self,
              case .activateApp(let b)? = other else {
            return false
        }
        return a.bundleIdentifier.lowercased() == b.bundleIdentifier.lowercased()
    }

    /// `true` if both represent the same action (using case-insensitive bundle id for `.activateApp`).
    public func matches(_ other: ActionReference?) -> Bool {
        guard let other else { return false }
        return self == other || activatesSameApp(as: other)
    }
}

/// One user change of a global gesture relative to the defaults (issue #72).
public enum BindingOverride: Hashable, Sendable {
    case bound(ActionReference)
    /// Tombstone: the default of this gesture is removed. Only stored for default gestures.
    case removed
}

/// One dictionary value that never fails to decode: anything that is not a valid gesture gives
/// `nil` and is dropped by the caller. Valid means a non-empty array of known direction names
/// without equal neighbors and with at most `RecognizerConfiguration.defaultMaximumDirections`
/// entries, the same rules as in profile JSON.
struct LossyGesture: Decodable {
    let gesture: Gesture?

    static func gesture(fromNames names: [String]) -> Gesture? {
        guard !names.isEmpty,
              names.count <= RecognizerConfiguration.defaultMaximumDirections else {
            return nil
        }
        var directions: [Direction] = []
        for name in names {
            guard let direction = Direction(rawValue: name), directions.last != direction else {
                return nil
            }
            directions.append(direction)
        }
        return Gesture(directions)
    }

    init(from decoder: any Decoder) throws {
        guard let names = try? decoder.singleValueContainer().decode([String].self) else {
            gesture = nil
            return
        }
        gesture = Self.gesture(fromNames: names)
    }
}

/// One stored override entry that never fails to decode.
struct LossyBindingOverrideEntry: Decodable {
    let gesture: Gesture?
    let override: BindingOverride?

    init(from decoder: any Decoder) throws {
        guard let value = try? JSONValue(from: decoder),
              case .object(let fields) = value else {
            self.gesture = nil
            self.override = nil
            return
        }

        let decodedGesture: Gesture?
        if let gestureValue = fields["gesture"],
           case .array(let elements) = gestureValue,
           elements.count <= RecognizerConfiguration.defaultMaximumDirections {
            var names: [String] = []
            var allStrings = true
            for element in elements {
                if case .string(let s) = element {
                    names.append(s)
                } else {
                    allStrings = false
                    break
                }
            }
            decodedGesture = allStrings ? LossyGesture.gesture(fromNames: names) : nil
        } else {
            decodedGesture = nil
        }

        let candidateKeys = ["action", "system", "userShortcut", "profileShortcut", "activateApp", "removed"]
        let presentKeys = candidateKeys.filter { fields[$0] != nil }

        guard presentKeys.count == 1, let key = presentKeys.first else {
            self.gesture = decodedGesture
            self.override = nil
            return
        }

        let decodedOverride: BindingOverride?
        switch key {
        case "action":
            if case .string(let s) = fields["action"], let a = GestureAction(rawValue: s) {
                decodedOverride = .bound(.builtIn(a))
            } else if case .string(let s) = fields["action"], s == "openFinder" {
                // Legacy: #78 dev builds only
                decodedOverride = .bound(.activateApp(.finder))
            } else {
                decodedOverride = nil
            }
        case "system":
            if case .string(let s) = fields["system"], let f = SystemFunction(rawValue: s) {
                decodedOverride = .bound(.system(f))
            } else {
                decodedOverride = nil
            }
        case "userShortcut":
            if case .string(let s) = fields["userShortcut"] {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                let hasControl = trimmed.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
                decodedOverride = (trimmed.isEmpty || hasControl) ? nil : .bound(.userShortcut(id: trimmed))
            } else {
                decodedOverride = nil
            }
        case "profileShortcut":
            if case .string(let s) = fields["profileShortcut"] {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                let hasControl = trimmed.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
                decodedOverride = (trimmed.isEmpty || hasControl) ? nil : .bound(.profileShortcut(title: trimmed))
            } else {
                decodedOverride = nil
            }
        case "activateApp":
            if case .object(let app) = fields["activateApp"], case .string(let id)? = app["bundleIdentifier"] {
                let name: String = if case .string(let n)? = app["name"] { n } else { "" }
                decodedOverride = LauncherApp(bundleIdentifier: id, name: name).map { .bound(.activateApp($0)) }
            } else {
                decodedOverride = nil
            }
        case "removed":
            if case .bool(true) = fields["removed"] {
                decodedOverride = .removed
            } else {
                decodedOverride = nil
            }
        default:
            decodedOverride = nil
        }

        self.gesture = decodedGesture
        self.override = decodedOverride
    }
}

/// Encoded form of one override entry. `nil` fields are skipped by the synthesized encoder.
struct EncodedOverrideEntry: Encodable, Equatable {
    let gesture: [String]
    let action: String?
    let system: String?
    let userShortcut: String?
    let profileShortcut: String?
    let activateApp: LauncherApp?
    let removed: Bool?
}

enum BindingOverrideCoding {
    /// Valid entries only; for a repeated gesture the first entry wins.
    static func decode(_ entries: [LossyBindingOverrideEntry]) -> [Gesture: BindingOverride] {
        var result: [Gesture: BindingOverride] = [:]
        for entry in entries {
            if let gesture = entry.gesture, let override = entry.override, result[gesture] == nil {
                result[gesture] = override
            }
        }
        return result
    }

    /// Sorted by `Gesture.precedesInHints`; empty gestures are skipped.
    static func encodedEntries(_ overrides: [Gesture: BindingOverride]) -> [EncodedOverrideEntry] {
        overrides
            .filter { !$0.key.isEmpty }
            .sorted { Gesture.precedesInHints($0.key, $1.key) }
            .map { gesture, override in
                let names = gesture.directions.map(\.rawValue)
                switch override {
                case .bound(.builtIn(let action)):
                    return EncodedOverrideEntry(gesture: names, action: action.rawValue, system: nil, userShortcut: nil, profileShortcut: nil, activateApp: nil, removed: nil)
                case .bound(.system(let function)):
                    return EncodedOverrideEntry(gesture: names, action: nil, system: function.rawValue, userShortcut: nil, profileShortcut: nil, activateApp: nil, removed: nil)
                case .bound(.userShortcut(let id)):
                    return EncodedOverrideEntry(gesture: names, action: nil, system: nil, userShortcut: id, profileShortcut: nil, activateApp: nil, removed: nil)
                case .bound(.profileShortcut(let title)):
                    return EncodedOverrideEntry(gesture: names, action: nil, system: nil, userShortcut: nil, profileShortcut: title, activateApp: nil, removed: nil)
                case .bound(.activateApp(let app)):
                    return EncodedOverrideEntry(gesture: names, action: nil, system: nil, userShortcut: nil, profileShortcut: nil, activateApp: app, removed: nil)
                case .removed:
                    return EncodedOverrideEntry(gesture: names, action: nil, system: nil, userShortcut: nil, profileShortcut: nil, activateApp: nil, removed: true)
                }
            }
    }
}
