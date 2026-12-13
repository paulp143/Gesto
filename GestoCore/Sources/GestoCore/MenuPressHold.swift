/// Buttons and the cancel key a popup menu swallowed and has not seen released yet (issue #229).
/// Shared by the app menu and the search menu, so both keep swallowed presses swallowed until
/// their release arrives. Plain value type, O(1) per call.
struct MenuPressHold: Sendable, Equatable {
    /// One bit per `PointerButton` whose down was swallowed and whose up has not arrived yet.
    private var buttons: UInt8 = 0
    var isCancelKeyHeld = false

    /// `true` while any swallowed press or cancel key still waits for its release.
    var isActive: Bool { buttons != 0 || isCancelKeyHeld }

    func isHeld(_ button: PointerButton) -> Bool { buttons & Self.bit(button) != 0 }

    mutating func hold(_ button: PointerButton) { buttons |= Self.bit(button) }

    mutating func release(_ button: PointerButton) { buttons &= ~Self.bit(button) }

    mutating func reset() {
        buttons = 0
        isCancelKeyHeld = false
    }

    private static func bit(_ button: PointerButton) -> UInt8 {
        switch button {
        case .primary: 1 << 0
        case .secondary: 1 << 1
        case .other(_): 1 << 2
        case .middle: 1 << 3
        }
    }
}
