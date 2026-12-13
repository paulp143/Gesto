/// Keys of the object form of a trigger in the settings file (issues #260, #279).
private enum TriggerObjectKey: String, CodingKey {
    case button, key, label, modifiers
}

/// Reads a trigger from the settings file. Accepts a preset identifier string or an object:
/// `{"button": 3}`, `{"button": 2, "modifiers": ["option", "command"]}`, `{"key": 105, "label": "F13",
/// "modifiers": ["control"]}` or `{"modifiers": ["control", "option"]}`. `value` is `nil` for anything
/// invalid; decoding never throws, so the caller falls back to the default.
struct LossyGestureTrigger: Decodable {
    let value: GestureTrigger?

    init(from decoder: Decoder) throws {
        value = Self.parse(decoder)
    }

    private static func parse(_ decoder: Decoder) -> GestureTrigger? {
        if let single = try? decoder.singleValueContainer(), let identifier = try? single.decode(String.self) {
            return GestureTrigger(presetIdentifier: identifier)
        }
        guard let object = try? decoder.container(keyedBy: TriggerObjectKey.self) else { return nil }
        let button: Int?
        let key: UInt16?
        let label: String?
        let names: [String]?
        do {
            button = try object.decodeIfPresent(Int.self, forKey: .button)
            key = try object.decodeIfPresent(UInt16.self, forKey: .key)
            label = try object.decodeIfPresent(String.self, forKey: .label)
            names = try object.decodeIfPresent([String].self, forKey: .modifiers)
        } catch {
            return nil
        }
        var modifiers: PointerModifiers = []
        if let names {
            guard let decoded = PointerModifiers.decoded(names: names) else { return nil }
            modifiers = decoded
        }
        switch (button, key) {
        case (.some, .some):
            return nil
        case let (.some(number), nil):
            guard let pointerButton = PointerButton(number: number) else { return nil }
            return GestureTrigger(button: pointerButton, modifiers: modifiers)
        case let (nil, .some(code)):
            guard let triggerKey = TriggerKey(code: code, label: label ?? "") else { return nil }
            return GestureTrigger(key: triggerKey, modifiers: modifiers)
        case (nil, nil):
            return GestureTrigger(holding: modifiers)
        }
    }
}

/// Writes a trigger for the settings file: a preset as its identifier string, every other trigger
/// as an object. Modifier names are written in the fixed order of `PointerModifiers.encodedNames`.
struct EncodedGestureTrigger: Encodable {
    let trigger: GestureTrigger

    init(_ trigger: GestureTrigger) {
        self.trigger = trigger
    }

    func encode(to encoder: Encoder) throws {
        if let identifier = trigger.presetIdentifier {
            var single = encoder.singleValueContainer()
            try single.encode(identifier)
            return
        }
        var object = encoder.container(keyedBy: TriggerObjectKey.self)
        switch trigger.input {
        case .button(let button):
            try object.encode(button.number, forKey: .button)
        case .key(let key):
            try object.encode(key.code, forKey: .key)
            try object.encode(key.label, forKey: .label)
        case .modifiers:
            break
        }
        if !trigger.modifiers.isEmpty {
            try object.encode(trigger.modifiers.encodedNames, forKey: .modifiers)
        }
    }
}

extension PointerModifiers {
    /// Settings names of the four modifiers, in the order they are written.
    private static let namedFlags: [(name: String, flag: PointerModifiers)] = [
        ("control", .control),
        ("option", .option),
        ("shift", .shift),
        ("command", .command),
    ]

    /// `nil` if any name is unknown. Duplicates are allowed.
    static func decoded(names: [String]) -> PointerModifiers? {
        var result: PointerModifiers = []
        for name in names {
            guard let entry = namedFlags.first(where: { $0.name == name }) else { return nil }
            result.insert(entry.flag)
        }
        return result
    }

    /// Settings names of the modifiers in the set, in the fixed order control, option, shift, command.
    var encodedNames: [String] {
        Self.namedFlags.filter { contains($0.flag) }.map(\.name)
    }
}
