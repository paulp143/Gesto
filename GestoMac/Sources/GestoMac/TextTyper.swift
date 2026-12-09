import AppKit

/// Types text into the focused field of the frontmost app (issue #229). Faked in tests.
@MainActor
protocol TextTyper: AnyObject {
    func type(_ text: String)
}

/// Types through synthetic Unicode key events, never through the clipboard. Each event carries at most
/// `maximumUTF16PerEvent` UTF-16 units, cut between characters, so no grapheme cluster is split.
@MainActor
final class CGEventTextTyper: TextTyper {
    static let maximumUTF16PerEvent = 20

    private let post: @MainActor ([UniChar]) -> Void

    init(post: @escaping @MainActor ([UniChar]) -> Void = CGEventBridge.postUnicodeString) {
        self.post = post
    }

    /// Splits `text` into chunks of at most `maximumUTF16PerEvent` UTF-16 units. A single character
    /// longer than that is dropped, never split.
    static func chunks(_ text: String) -> [[UniChar]] {
        var result: [[UniChar]] = []
        var current: [UniChar] = []
        for character in text {
            let units = Array(String(character).utf16)
            guard units.count <= maximumUTF16PerEvent else { continue }
            if current.count + units.count > maximumUTF16PerEvent {
                result.append(current)
                current = []
            }
            current.append(contentsOf: units)
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }

    func type(_ text: String) {
        for chunk in Self.chunks(text) {
            post(chunk)
        }
    }
}
