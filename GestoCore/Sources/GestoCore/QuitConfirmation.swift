import Foundation

/// The confirmation step of "quit app" (issue #77): after the quit gesture, only `gesture` quits,
/// any other stroke cancels. No time limit.
public struct QuitConfirmation: Equatable, Sendable {
    public static let defaultGesture = Gesture(.up, .down, .up, .right)
    public static let `default` = QuitConfirmation()

    /// `false`: the quit gesture sends ⌘Q at once. Default `true`.
    public var isEnabled: Bool
    /// Non-empty, at most `RecognizerConfiguration.defaultMaximumDirections` directions.
    /// Change it through `GestoSettings.setQuitConfirmationGesture(_:defaults:)`.
    public internal(set) var gesture: Gesture

    /// An empty or too long `gesture` becomes `defaultGesture`.
    public init(isEnabled: Bool = true, gesture: Gesture = QuitConfirmation.defaultGesture) {
        self.isEnabled = isEnabled
        self.gesture = (gesture.isEmpty || gesture.directions.count > RecognizerConfiguration.defaultMaximumDirections)
            ? Self.defaultGesture : gesture
    }
}

/// Why a recorded confirmation gesture is refused.
public enum QuitConfirmationRejection: Equatable, Sendable {
    case emptyGesture
    case tooManyDirections
    /// The gesture already quits globally; confirming with it would be the same stroke twice.
    case sameAsQuitGesture(Gesture)
}

extension GestoSettings {
    /// Global gestures whose effective action is `quitApp`, in hint order.
    public func quitGestures(defaults: ActionMap) -> [Gesture] {
        globalGestures(for: .builtIn(.quitApp), defaults: defaults)
    }

    public mutating func setQuitConfirmationEnabled(_ enabled: Bool) {
        quitConfirmation.isEnabled = enabled
    }

    /// Stores `gesture` as the confirmation gesture. `nil` on success. Refuses empty or too long
    /// gestures and every global quit gesture. Gestures bound to other actions are allowed: the
    /// confirmation is modal, so it wins while pending. Profile bindings are not consulted.
    @discardableResult
    public mutating func setQuitConfirmationGesture(_ gesture: Gesture, defaults: ActionMap) -> QuitConfirmationRejection? {
        guard !gesture.isEmpty else { return .emptyGesture }
        guard gesture.directions.count <= RecognizerConfiguration.defaultMaximumDirections else { return .tooManyDirections }
        if quitGestures(defaults: defaults).contains(gesture) { return .sameAsQuitGesture(gesture) }
        quitConfirmation.gesture = gesture
        return nil
    }

    /// Ensures `quitConfirmation.gesture` never matches any global `quitApp` gesture.
    mutating func resolveQuitConfirmationCollision(defaults: ActionMap) {
        let quit = quitGestures(defaults: defaults)
        guard quit.contains(quitConfirmation.gesture) else { return }
        if !quit.contains(QuitConfirmation.defaultGesture) {
            quitConfirmation.gesture = QuitConfirmation.defaultGesture
        } else {
            quitConfirmation.isEnabled = false
        }
    }
}

/// Stored value that never fails to decode: field-wise defaults. A non-boolean "enabled" takes
/// `true`; a "gesture" that is not valid by the `LossyGesture` rules takes `defaultGesture`.
struct LossyQuitConfirmation: Decodable {
    let value: QuitConfirmation

    init(from decoder: any Decoder) throws {
        guard let json = try? JSONValue(from: decoder), case .object(let fields) = json else {
            value = .default
            return
        }
        var isEnabled = true
        if case .bool(let flag)? = fields["enabled"] {
            isEnabled = flag
        }
        var gesture = QuitConfirmation.defaultGesture
        if case .array(let items)? = fields["gesture"] {
            let names = items.compactMap { item -> String? in
                if case .string(let name) = item { name } else { nil }
            }
            if names.count == items.count, let parsed = LossyGesture.gesture(fromNames: names) {
                gesture = parsed
            }
        }
        value = QuitConfirmation(isEnabled: isEnabled, gesture: gesture)
    }
}

/// Encoded form: {"enabled": true, "gesture": ["up","down","up","right"]}.
struct EncodedQuitConfirmation: Encodable, Equatable {
    let enabled: Bool
    let gesture: [String]

    init(_ confirmation: QuitConfirmation) {
        enabled = confirmation.isEnabled
        gesture = confirmation.gesture.directions.map(\.rawValue)
    }
}
