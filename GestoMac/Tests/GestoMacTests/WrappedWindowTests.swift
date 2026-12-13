import AppKit
import Testing

@Suite("Wrapped window (issue #217)")
@MainActor
struct WrappedWindowTests {
    private static func window() -> WrappedNSWindow {
        let window = WrappedNSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 760),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        return window
    }

    private static func keyEvent(_ characters: String, modifiers: NSEvent.ModifierFlags, in window: NSWindow) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: 0
        ))
    }

    @Test("⌘W is handled by the window")
    func commandWIsHandled() throws {
        let window = Self.window()
        let event = try Self.keyEvent("w", modifiers: [.command], in: window)
        #expect(window.performKeyEquivalent(with: event))
    }

    @Test("⌘Q and a plain W are passed on, not handled by the window")
    func otherKeysAreNotHandled() throws {
        let window = Self.window()
        let quit = try Self.keyEvent("q", modifiers: [.command], in: window)
        let plainW = try Self.keyEvent("w", modifiers: [], in: window)
        #expect(!window.performKeyEquivalent(with: quit))
        #expect(!window.performKeyEquivalent(with: plainW))
    }
}
