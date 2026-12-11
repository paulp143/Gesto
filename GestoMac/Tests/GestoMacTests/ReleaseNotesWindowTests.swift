import AppKit
import GestoCore
import SwiftUI
import Testing

/// Builds a key event as AppKit delivers it to `performKeyEquivalent`.
private func keyEvent(characters: String, modifiers: NSEvent.ModifierFlags, keyCode: UInt16) throws -> NSEvent {
    try #require(NSEvent.keyEvent(
        with: .keyDown,
        location: .zero,
        modifierFlags: modifiers,
        timestamp: 0,
        windowNumber: 0,
        context: nil,
        characters: characters,
        charactersIgnoringModifiers: characters,
        isARepeat: false,
        keyCode: keyCode
    ))
}

@MainActor
@Suite("Release notes window (issue #242)")
struct ReleaseNotesWindowTests {
    @Test("The window is configured as specified")
    func windowConfiguration() {
        let handle = AppKitReleaseNotesWindow()
        #expect(handle.window.title == "Neuerungen in Gesto")
        #expect(!handle.window.isReleasedWhenClosed)
        #expect(handle.window.styleMask.contains(.resizable))
        #expect(handle.window.minSize == NSSize(width: 420, height: 320))
    }

    @Test("⌘W closes the window and fires onClose once")
    func commandWCloses() throws {
        let handle = AppKitReleaseNotesWindow()
        var closes = 0
        handle.onClose = { closes += 1 }
        handle.show(sections: [])
        let event = try keyEvent(characters: "w", modifiers: [.command], keyCode: 13)
        #expect(handle.window.performKeyEquivalent(with: event))
        #expect(closes == 1)
    }

    @Test("Other shortcuts do not close the window")
    func otherShortcutsDoNotClose() throws {
        let handle = AppKitReleaseNotesWindow()
        handle.show(sections: [])
        let event = try keyEvent(characters: "q", modifiers: [.command], keyCode: 12)
        #expect(!handle.window.performKeyEquivalent(with: event))
    }

    @Test("The view lays out with and without sections")
    func viewLaysOut() throws {
        let empty = NSHostingView(rootView: ReleaseNotesView(sections: [], close: {}))
        #expect(empty.fittingSize.height > 0)
        let section = ReleaseNotesSection(
            version: try #require(ReleaseVersion("0.1.2")),
            groups: [ReleaseNotesGroup(kind: .new, items: ["Eins", "Zwei"])]
        )
        let filled = NSHostingView(rootView: ReleaseNotesView(sections: [section], close: {}))
        #expect(filled.fittingSize.height > 0)
    }
}
