import Foundation
import Testing
@testable import GestoCore

/// One trigger fixture file (issue #284): a trigger in the settings format, a recorded path from `Fixtures`,
/// the platform events as tokens, and the decision of the last event.
struct TriggerFixture: Decodable {
    let name: String
    let trigger: LossyGestureTrigger
    let path: String
    let events: [String]
    let expected: Expected

    enum Expected: Decodable {
        case gesture([Direction])
        case replay
        case passThrough

        private enum Keys: String, CodingKey {
            case gesture, replay, noDecision = "none"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: Keys.self)
            if let directions = try container.decodeIfPresent([Direction].self, forKey: .gesture) {
                self = .gesture(directions)
            } else if try container.decodeIfPresent(Bool.self, forKey: .replay) == true {
                self = .replay
            } else if try container.decodeIfPresent(Bool.self, forKey: .noDecision) == true {
                self = .passThrough
            } else {
                throw DecodingError.dataCorruptedError(
                    forKey: .gesture,
                    in: container,
                    debugDescription: "expected gesture, replay or none"
                )
            }
        }
    }
}

enum TriggerFixtureError: Error {
    case unknownToken(String)
    case missingPath
}

/// Trigger fixtures (issue #284): one JSON file per trigger case under TriggerFixtures. The events of a file
/// are fed to a fresh `StrokeTracker` the way the platform layer delivers them, and the decision of the last
/// event must match `expected`.
@Suite("Trigger fixtures")
struct TriggerFixtureTests {
    static let names = [
        "pointer_side3_down",
        "pointer_side4_click",
        "pointer_option_command_middle_left",
        "pointer_option_command_middle_wrong_modifiers",
        "pointer_command_secondary_up_right",
        "key_f13_down_right_with_repeats",
        "key_f13_tap",
        "key_f13_click_cancels",
        "key_control_f13_wrong_modifiers",
        "key_f13_other_key_cancels",
        "modifiers_control_option_up_left",
        "modifiers_control_option_partial_release",
        "modifiers_control_option_still",
        "modifiers_shift_other_key_cancels",
    ]

    static func directory() throws -> URL {
        guard let url = Bundle.module.url(forResource: "TriggerFixtures", withExtension: nil) else {
            throw FixtureError.missingFixtureDirectory
        }
        return url
    }

    @Test func everyFixtureIsListed() throws {
        let files = try FileManager.default
            .contentsOfDirectory(at: Self.directory(), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { $0.deletingPathExtension().lastPathComponent }
        #expect(Set(files) == Set(Self.names))
    }

    @Test(arguments: TriggerFixtureTests.names)
    func everyTriggerFixturePasses(name: String) throws {
        let url = try Self.directory().appendingPathComponent("\(name).json")
        let fixture = try JSONDecoder().decode(TriggerFixture.self, from: Data(contentsOf: url))
        #expect(fixture.name == name)
        let trigger = try #require(fixture.trigger.value)
        let path = try Fixtures.load(fixture.path).points
        let first = try #require(path.first)

        var tracker = StrokeTracker(trigger: trigger)
        var decision = StrokeDecision.passThrough
        for token in fixture.events {
            for step in try Self.steps(for: token, trigger: trigger, path: path) {
                decision = Self.apply(step, to: &tracker)
            }
        }
        switch fixture.expected {
        case .gesture(let directions):
            #expect(decision == .deliver(Gesture(directions)))
        case .replay:
            #expect(decision == .replayClick(at: first))
        case .passThrough:
            #expect(decision == .passThrough)
        }
    }

    /// One platform input for the tracker.
    private enum Step {
        case pointer(PointerEvent)
        case key(TriggerKeyInput, GesturePoint)
        case move(GesturePoint)
    }

    private static func apply(_ step: Step, to tracker: inout StrokeTracker) -> StrokeDecision {
        switch step {
        case .pointer(let event):
            tracker.handleWithFeedback(event).decision
        case .key(let input, let point):
            tracker.handleKey(input, at: point).decision
        case .move(let point):
            tracker.handleMove(to: point).decision
        }
    }

    /// The platform inputs of one event token for `trigger`. Key tokens apply to key and modifier triggers,
    /// pointer tokens to button triggers; the other kind is empty.
    private static func steps(for token: String, trigger: GestureTrigger, path: [GesturePoint]) throws -> [Step] {
        guard let first = path.first, let last = path.last else { throw TriggerFixtureError.missingPath }
        let middle = Array(path.dropFirst().dropLast())
        let modifiers = trigger.requiredModifiers ?? []
        // The lowest set modifier bit: the first modifier of the set, in the order of the raw bits.
        let firstModifier = PointerModifiers(rawValue: modifiers.rawValue & (0 &- modifiers.rawValue))
        let restModifiers = PointerModifiers(rawValue: modifiers.rawValue & ~firstModifier.rawValue)
        let key = trigger.input
        switch token {
        case "press":
            switch key {
            case .button(let button):
                return [.pointer(PointerEvent(.down, button: button, at: first, modifiers: modifiers))]
            case .key(let triggerKey):
                return [.key(.keyDown(code: triggerKey.code, modifiers: trigger.modifiers, isRepeat: false), first)]
            case .modifiers:
                return [.key(.modifiersChanged(trigger.modifiers), first)]
            }
        case "pressPartial":
            guard case .modifiers = key else { return try steps(for: "press", trigger: trigger, path: path) }
            return [.key(.modifiersChanged(firstModifier), first)]
        case "pressWithout":
            switch key {
            case .button(let button):
                return [.pointer(PointerEvent(.down, button: button, at: first))]
            case .key(let triggerKey):
                return [.key(.keyDown(code: triggerKey.code, modifiers: [], isRepeat: false), first)]
            case .modifiers:
                return [.key(.modifiersChanged([]), first)]
            }
        case "repeat":
            guard case .key(let triggerKey) = key else { return [] }
            return [.key(.keyDown(code: triggerKey.code, modifiers: trigger.modifiers, isRepeat: true), first)]
        case "moves":
            return moves(middle, button: key.button, modifiers: modifiers)
        case "movesHalf":
            return moves(Array(middle.prefix(middle.count / 2)), button: key.button, modifiers: modifiers)
        case "click":
            return [
                .pointer(PointerEvent(.down, button: .primary, at: first)),
                .pointer(PointerEvent(.up, button: .primary, at: first)),
            ]
        case "otherKey":
            guard !trigger.isButtonTrigger else { return [] }
            return [
                .key(.keyDown(code: 30, modifiers: [], isRepeat: false), first),
                .key(.keyUp(code: 30), first),
            ]
        case "releasePartial":
            guard case .modifiers = key else { return [] }
            return [.key(.modifiersChanged(restModifiers), last)]
        case "release":
            return release(at: last, key: key, modifiers: modifiers, trigger: trigger)
        case "releaseInPlace":
            return release(at: first, key: key, modifiers: modifiers, trigger: trigger)
        default:
            throw TriggerFixtureError.unknownToken(token)
        }
    }

    private static func moves(_ points: [GesturePoint], button: PointerButton?, modifiers: PointerModifiers) -> [Step] {
        if let button {
            return points.map { .pointer(PointerEvent(.dragged, button: button, at: $0, modifiers: modifiers)) }
        }
        return points.map { .move($0) }
    }

    private static func release(at point: GesturePoint, key: GestureTrigger.Input, modifiers: PointerModifiers, trigger: GestureTrigger) -> [Step] {
        switch key {
        case .button(let button):
            [.pointer(PointerEvent(.up, button: button, at: point, modifiers: modifiers))]
        case .key(let triggerKey):
            [.key(.keyUp(code: triggerKey.code), point)]
        case .modifiers:
            [.key(.modifiersChanged([]), point)]
        }
    }
}

private extension GestureTrigger.Input {
    /// The pressed button, or `nil` for key and modifier triggers.
    var button: PointerButton? {
        if case .button(let button) = self { button } else { nil }
    }
}

private extension GestureTrigger {
    /// `true` for a mouse-button trigger.
    var isButtonTrigger: Bool { !isKeyTrigger }
}
