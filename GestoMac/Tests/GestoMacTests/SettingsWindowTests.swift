import AppKit
import SwiftUI
import Testing

private struct KeyRow: Sendable, CustomTestStringConvertible {
    let name: String
    let characters: String
    let modifiers: NSEvent.ModifierFlags
    let keyCode: UInt16
    let isClose: Bool

    var testDescription: String { name }
}

private let keyRows: [KeyRow] = [
    KeyRow(name: "⌘W", characters: "w", modifiers: [.command], keyCode: 13, isClose: true),
    KeyRow(name: "⌘W with Caps Lock", characters: "w", modifiers: [.command, .capsLock], keyCode: 13, isClose: true),
    KeyRow(name: "⌘⇧W", characters: "W", modifiers: [.command, .shift], keyCode: 13, isClose: false),
    KeyRow(name: "⌥⌘W", characters: "w", modifiers: [.command, .option], keyCode: 13, isClose: false),
    KeyRow(name: "⌃⌘W", characters: "w", modifiers: [.command, .control], keyCode: 13, isClose: false),
    KeyRow(name: "w", characters: "w", modifiers: [], keyCode: 13, isClose: false),
    KeyRow(name: "⌘Q", characters: "q", modifiers: [.command], keyCode: 12, isClose: false),
]

@MainActor
@Suite("Settings window", .serialized)
struct SettingsWindowTests {
    init() {
        // The test bundle has no host app; make sure an application object exists before
        // AppKit windows are created.
        _ = NSApplication.shared
    }

    @Test("window is configured as specified")
    func windowConfiguration() {
        let handle = AppKitSettingsWindow(selection: SettingsTabSelection())
        let window = handle.window
        #expect(window.title == "Gesto-Einstellungen")
        #expect(window.styleMask.contains(.titled))
        #expect(window.styleMask.contains(.closable))
        #expect(!window.styleMask.contains(.resizable))
        #expect(!window.styleMask.contains(.miniaturizable))
        #expect(window.isReleasedWhenClosed == false)
        #expect(window.level == .normal)
        #expect(window.tabbingMode == .disallowed)
        #expect(window.frameAutosaveName == "GestoSettingsWindow")
        #expect(window.delegate === handle)
        #expect(window.contentViewController is NSHostingController<SettingsView>)
    }

    @Test("windowWillClose calls onClose exactly once")
    func willCloseCallsOnCloseOnce() {
        let handle = AppKitSettingsWindow(selection: SettingsTabSelection())
        var calls = 0
        handle.onClose = { calls += 1 }
        let notification = Notification(name: NSWindow.willCloseNotification, object: handle.window)
        handle.windowWillClose(notification)
        handle.windowWillClose(notification)
        #expect(calls == 1)
        #expect(handle.onClose == nil)
    }

    @Test("detects only ⌘W as the close shortcut", arguments: keyRows)
    private func closeShortcut(_ row: KeyRow) throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: row.modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: row.characters,
            charactersIgnoringModifiers: row.characters,
            isARepeat: false,
            keyCode: row.keyCode
        ))
        #expect(SettingsWindow.isCloseShortcut(event) == row.isClose)
    }

    @Test("production factory makes an AppKit window")
    func factoryMakesAppKitWindow() {
        let handle = AppKitSettingsWindowFactory().makeWindow(selection: SettingsTabSelection())
        #expect(handle is AppKitSettingsWindow)
    }
}
