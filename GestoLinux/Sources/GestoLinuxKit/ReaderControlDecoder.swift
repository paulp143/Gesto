import GestoCore

/// A message of the daemon's control pipe (issues #177, #282): a new tolerance, a new trigger, or a key event of the
/// trigger. Every message is 9 bytes: a tag, then 8 payload bytes, little endian.
public enum ReaderControlMessage: Sendable, Equatable {
    case tolerance(Double)
    case trigger(ReaderTriggerSpec)
    case keyInput(TriggerKeyInput)
    /// A new probe connection of the GNOME Shell extension, a descriptor the reader then owns; -1 means none.
    case shellProbe(Int32)
    /// The stroke of a key or modifier trigger ends without a gesture, because its release will not arrive.
    case cancelKeyStroke
    /// The page in front is blocked (`true`) or not (issue #336): a press of the trigger button while it is blocked
    /// passes through. A stroke that is running is not touched.
    case gesturesBlocked(Bool)
}

/// A trigger as the reader thread needs it: its kind, button number, modifiers and key code. The key label does not
/// travel; the reader only matches codes.
public struct ReaderTriggerSpec: Sendable, Equatable {
    /// 0 button, 1 key, 2 modifiers.
    let kind: UInt8
    let button: UInt8
    let modifiers: UInt8
    let keyCode: UInt16

    public init(_ trigger: GestureTrigger) {
        modifiers = trigger.modifiers.rawValue
        switch trigger.input {
        case .button(let button):
            kind = 0
            self.button = UInt8(clamping: button.number)
            keyCode = 0
        case .key(let key):
            kind = 1
            button = 0
            keyCode = key.code
        case .modifiers:
            kind = 2
            button = 0
            keyCode = 0
        }
    }

    init(kind: UInt8, button: UInt8, modifiers: UInt8, keyCode: UInt16) {
        self.kind = kind
        self.button = button
        self.modifiers = modifiers
        self.keyCode = keyCode
    }

    /// The trigger of the message. A message that cannot be a trigger gives the right-button drag.
    public func trigger() -> GestureTrigger {
        let pointerModifiers = PointerModifiers(rawValue: modifiers)
        switch kind {
        case 0:
            guard let pointerButton = PointerButton(number: Int(button)),
                  let trigger = GestureTrigger(button: pointerButton, modifiers: pointerModifiers) else {
                return .secondaryButtonDrag
            }
            return trigger
        case 1:
            // The label is display-only and does not travel; the reader needs the code alone.
            guard let key = TriggerKey(code: keyCode, label: "?") else { return .secondaryButtonDrag }
            return GestureTrigger(key: key, modifiers: pointerModifiers)
        case 2:
            return GestureTrigger(holding: pointerModifiers) ?? .secondaryButtonDrag
        default:
            return .secondaryButtonDrag
        }
    }
}

/// Encodes and decodes the control pipe. Bytes may arrive in pieces, so the decoder keeps the rest of an incomplete
/// message. Pure, so the framing is tested without a reader thread.
public struct ReaderControlDecoder: Sendable {
    /// Bytes of every message: the tag and 8 payload bytes.
    public static let messageSize = 9

    private static let toleranceTag: UInt8 = 1
    private static let triggerTag: UInt8 = 2
    private static let keyInputTag: UInt8 = 3
    private static let shellProbeTag: UInt8 = 4
    private static let cancelKeyStrokeTag: UInt8 = 5
    private static let gesturesBlockedTag: UInt8 = 6

    /// Bytes of a message that arrived in pieces. A pipe write of 9 bytes is atomic, so this stays empty in practice.
    private var remainder: [UInt8] = []

    public init() {}

    /// The bytes the writer sends for `message`.
    public static func encode(_ message: ReaderControlMessage) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: messageSize)
        switch message {
        case .tolerance(let length):
            bytes[0] = toleranceTag
            put(length.bitPattern, count: 8, at: 1, into: &bytes)
        case .trigger(let spec):
            bytes[0] = triggerTag
            bytes[1] = spec.kind
            bytes[2] = spec.button
            bytes[3] = spec.modifiers
            put(UInt64(spec.keyCode), count: 2, at: 4, into: &bytes)
        case .keyInput(let input):
            bytes[0] = keyInputTag
            switch input {
            case .keyDown(let code, let modifiers, let isRepeat):
                bytes[1] = 0
                bytes[2] = modifiers.rawValue
                bytes[3] = isRepeat ? 1 : 0
                put(UInt64(code), count: 2, at: 4, into: &bytes)
            case .keyUp(let code):
                bytes[1] = 1
                put(UInt64(code), count: 2, at: 4, into: &bytes)
            case .modifiersChanged(let modifiers):
                bytes[1] = 2
                bytes[2] = modifiers.rawValue
            }
        case .shellProbe(let descriptor):
            bytes[0] = shellProbeTag
            put(UInt64(UInt32(bitPattern: descriptor)), count: 4, at: 1, into: &bytes)
        case .cancelKeyStroke:
            bytes[0] = cancelKeyStrokeTag
        case .gesturesBlocked(let blocked):
            bytes[0] = gesturesBlockedTag
            bytes[1] = blocked ? 1 : 0
        }
        return bytes
    }

    /// Adds `bytes` and appends every complete message to `messages`, in order. Messages with an unusable tolerance
    /// or an unknown tag are skipped.
    public mutating func append<Bytes: Collection>(_ bytes: Bytes, into messages: inout [ReaderControlMessage]) where Bytes.Element == UInt8 {
        remainder.append(contentsOf: bytes)
        var index = 0
        while remainder.count - index >= Self.messageSize {
            if let message = Self.decode(remainder[index..<(index + Self.messageSize)]) {
                messages.append(message)
            }
            index += Self.messageSize
        }
        remainder.removeFirst(index)
    }

    private static func decode(_ bytes: ArraySlice<UInt8>) -> ReaderControlMessage? {
        let start = bytes.startIndex
        switch bytes[start] {
        case toleranceTag:
            let length = Double(bitPattern: read(bytes, at: 1, count: 8))
            return length.isFinite && length > 0 ? .tolerance(length) : nil
        case triggerTag:
            return .trigger(ReaderTriggerSpec(
                kind: bytes[start + 1],
                button: bytes[start + 2],
                modifiers: bytes[start + 3],
                keyCode: UInt16(truncatingIfNeeded: read(bytes, at: 4, count: 2))
            ))
        case keyInputTag:
            let modifiers = PointerModifiers(rawValue: bytes[start + 2])
            let code = UInt16(truncatingIfNeeded: read(bytes, at: 4, count: 2))
            switch bytes[start + 1] {
            case 0: return .keyInput(.keyDown(code: code, modifiers: modifiers, isRepeat: bytes[start + 3] != 0))
            case 1: return .keyInput(.keyUp(code: code))
            case 2: return .keyInput(.modifiersChanged(modifiers))
            default: return nil
            }
        case shellProbeTag:
            return .shellProbe(Int32(bitPattern: UInt32(truncatingIfNeeded: read(bytes, at: 1, count: 4))))
        case cancelKeyStrokeTag:
            return .cancelKeyStroke
        case gesturesBlockedTag:
            return .gesturesBlocked(bytes[start + 1] != 0)
        default:
            return nil
        }
    }

    /// Writes the low `count` bytes of `value` little endian at `offset`.
    private static func put(_ value: UInt64, count: Int, at offset: Int, into bytes: inout [UInt8]) {
        for index in 0..<count {
            bytes[offset + index] = UInt8(truncatingIfNeeded: value >> UInt64(8 * index))
        }
    }

    /// Reads `count` little-endian bytes at `offset` of the message.
    private static func read(_ bytes: ArraySlice<UInt8>, at offset: Int, count: Int) -> UInt64 {
        var value: UInt64 = 0
        for index in 0..<count {
            value |= UInt64(bytes[bytes.startIndex + offset + index]) << UInt64(8 * index)
        }
        return value
    }
}
