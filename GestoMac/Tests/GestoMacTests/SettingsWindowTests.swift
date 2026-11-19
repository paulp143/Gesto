import AppKit
import SwiftUI
import Testing

private struct KeyRow: Sendable, CustomTestStringConvertible {
    let name: String
    let characters: String
    let modifiers: NSEvent.ModifierFlags
    let keyCode: UInt16
    let isClose: Bool
    var type: NSEvent.EventType = .keyDown

    var testDescription: String { name }
}

private let keyRows: [KeyRow] = [
    KeyRow(name: "⌘W", characters: "w", modifiers: [.command], keyCode: 13, isClose: true),
    KeyRow(name: "⌘W with Caps Lock", characters: "w", modifiers: [.command, .capsLock], keyCode: 13, isClose: true),
    KeyRow(name: "⌘W with Caps Lock, uppercase", characters: "W", modifiers: [.command, .capsLock], keyCode: 13, isClose: true),
    KeyRow(name: "⌘W key up", characters: "w", modifiers: [.command], keyCode: 13, isClose: false, type: .keyUp),
    KeyRow(name: "⌘⇧W", characters: "W", modifiers: [.command, .shift], keyCode: 13, isClose: false),
    KeyRow(name: "⌥⌘W", characters: "w", modifiers: [.command, .option], keyCode: 13, isClose: false),
    KeyRow(name: "⌃⌘W", characters: "w", modifiers: [.command, .control], keyCode: 13, isClose: false),
    KeyRow(name: "w", characters: "w", modifiers: [], keyCode: 13, isClose: false),
    KeyRow(name: "⌘Q", characters: "q", modifiers: [.command], keyCode: 12, isClose: false),
]

/// Builds a key event as AppKit delivers it to `performKeyEquivalent`.
private func keyEvent(
    _ type: NSEvent.EventType = .keyDown,
    characters: String,
    modifiers: NSEvent.ModifierFlags,
    keyCode: UInt16
) throws -> NSEvent {
    try #require(NSEvent.keyEvent(
        with: type,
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

/// Production window whose `show()` does nothing, so tests never activate the app or put a
/// window on screen. Forwards `onClose` to the real AppKit delegate.
@MainActor
private final class OffscreenSettingsWindow: SettingsWindowHandle {
    let inner: AppKitSettingsWindow

    init(selection: SettingsTabSelection) {
        inner = AppKitSettingsWindow(selection: selection, dependencies: makeTestSettingsDependencies())
    }

    var onClose: (@MainActor () -> Void)? {
        get { inner.onClose }
        set { inner.onClose = newValue }
    }

    func show() {}
}

/// Factory for `OffscreenSettingsWindow` that remembers the last window without owning it.
@MainActor
private final class OffscreenSettingsWindowFactory: SettingsWindowFactory {
    weak var lastWindow: SettingsWindow?

    func makeWindow(selection: SettingsTabSelection) -> any SettingsWindowHandle {
        let handle = OffscreenSettingsWindow(selection: selection)
        lastWindow = handle.inner.window
        return handle
    }
}

@MainActor
@Suite("Settings window", .serialized)
struct SettingsWindowTests {
    init() {
        // The test bundle has no host app; make sure an application object exists before
        // AppKit windows are created.
        _ = NSApplication.shared
    }

    /// Creates a production window, passes it to `body` and releases it before returning, so
    /// the next test can claim the frame autosave name regardless of test order.
    private func withSettingsWindow(
        selection: SettingsTabSelection = SettingsTabSelection(),
        _ body: (AppKitSettingsWindow) throws -> Void
    ) rethrows {
        try autoreleasepool {
            try body(AppKitSettingsWindow(selection: selection, dependencies: makeTestSettingsDependencies()))
        }
    }

    @Test("window is configured as specified")
    func windowConfiguration() {
        withSettingsWindow { handle in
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
            #expect(window.styleMask.contains(.fullSizeContentView))
            #expect(window.titlebarAppearsTransparent)
        }
    }

    @Test("no toolbar is bridged since the sidebar replaced the tab switcher (issue #95)")
    func bridgesNoToolbar() throws {
        try withSettingsWindow { handle in
            let hosting = try #require(handle.window.contentViewController as? NSHostingController<SettingsView>)
            #expect(hosting.sceneBridgingOptions.isEmpty)
            #expect(handle.window.toolbar == nil)
        }
    }

    @Test("a new window reclaims the autosave name after the old one is released")
    func reopenedWindowReclaimsAutosaveName() {
        withSettingsWindow { first in
            #expect(first.window.frameAutosaveName == AppKitSettingsWindow.frameAutosaveName)
        }
        withSettingsWindow { second in
            #expect(second.window.frameAutosaveName == AppKitSettingsWindow.frameAutosaveName)
        }
    }

    @Test("windowWillClose calls onClose exactly once")
    func willCloseCallsOnCloseOnce() {
        withSettingsWindow { handle in
            var calls = 0
            handle.onClose = { calls += 1 }
            let notification = Notification(name: NSWindow.willCloseNotification, object: handle.window)
            handle.windowWillClose(notification)
            handle.windowWillClose(notification)
            #expect(calls == 1)
            #expect(handle.onClose == nil)
        }
    }

    @Test("detects only ⌘W as the close shortcut", arguments: keyRows)
    private func closeShortcut(_ row: KeyRow) throws {
        let event = try keyEvent(row.type, characters: row.characters, modifiers: row.modifiers, keyCode: row.keyCode)
        #expect(SettingsWindow.isCloseShortcut(event) == row.isClose)
    }

    @Test("⌘W closes the window through performKeyEquivalent")
    func commandWClosesWindow() throws {
        try withSettingsWindow { handle in
            var calls = 0
            handle.onClose = { calls += 1 }
            let event = try keyEvent(characters: "w", modifiers: [.command], keyCode: 13)
            #expect(handle.window.performKeyEquivalent(with: event))
            #expect(calls == 1)
        }
    }

    @Test("other key equivalents go to super and keep the window open")
    func otherKeyEquivalentsFallThrough() throws {
        try withSettingsWindow { handle in
            var calls = 0
            handle.onClose = { calls += 1 }
            let event = try keyEvent(characters: "q", modifiers: [.command], keyCode: 12)
            #expect(!handle.window.performKeyEquivalent(with: event))
            #expect(calls == 0)
        }
    }

    @Test("closing the real window releases it in the controller")
    func realCloseReleasesThroughController() throws {
        let factory = OffscreenSettingsWindowFactory()
        let controller = SettingsWindowController(factory: factory)
        try autoreleasepool {
            controller.show()
            let window = try #require(factory.lastWindow)
            window.close()
        }
        #expect(!controller.isWindowOpen)
        #expect(factory.lastWindow == nil)
    }

    @Test("⌘W on the real window releases it in the controller")
    func commandWReleasesThroughController() throws {
        let factory = OffscreenSettingsWindowFactory()
        let controller = SettingsWindowController(factory: factory)
        try autoreleasepool {
            controller.show()
            let window = try #require(factory.lastWindow)
            let event = try keyEvent(characters: "w", modifiers: [.command], keyCode: 13)
            #expect(window.performKeyEquivalent(with: event))
        }
        #expect(!controller.isWindowOpen)
        #expect(factory.lastWindow == nil)
    }

    @Test("every pane lays out without the window on screen", arguments: SettingsTab.allCases)
    func everyPaneLaysOut(_ tab: SettingsTab) {
        let selection = SettingsTabSelection()
        selection.tab = tab
        withSettingsWindow(selection: selection) { handle in
            handle.window.contentView?.layoutSubtreeIfNeeded()
            #expect(handle.window.contentViewController is NSHostingController<SettingsView>)
        }
    }

    @Test("production factory makes an AppKit window")
    func factoryMakesAppKitWindow() {
        autoreleasepool {
            let handle = AppKitSettingsWindowFactory(dependencies: makeTestSettingsDependencies())
                .makeWindow(selection: SettingsTabSelection())
            #expect(handle is AppKitSettingsWindow)
        }
    }

    // MARK: Placement (issue #95)

    @Test("a frame is usable only when it lies fully on a screen")
    func frameVisibilityRule() {
        let screen = NSRect(x: 0, y: 0, width: 1512, height: 949)
        let other = NSRect(x: 1512, y: 0, width: 1920, height: 1080)
        let inside = NSRect(x: 282, y: 150, width: 950, height: 632)
        let hangingBelow = NSRect(x: 282, y: -531, width: 950, height: 632)
        let hangingRight = NSRect(x: 1200, y: 150, width: 950, height: 632)
        #expect(AppKitSettingsWindow.isFullyVisible(inside, in: [screen]))
        #expect(!AppKitSettingsWindow.isFullyVisible(hangingBelow, in: [screen]))
        #expect(!AppKitSettingsWindow.isFullyVisible(hangingRight, in: [screen]))
        #expect(AppKitSettingsWindow.isFullyVisible(hangingRight, in: [screen, NSRect(x: 1000, y: 0, width: 2000, height: 1080)]))
        #expect(!AppKitSettingsWindow.isFullyVisible(inside, in: []))
        #expect(AppKitSettingsWindow.isFullyVisible(inside, in: [other, screen]))
    }

    @Test("a new window has the fixed content size before it is shown")
    func contentSizeIsFixedFromTheStart() {
        withSettingsWindow { handle in
            let content = handle.window.contentRect(forFrameRect: handle.window.frame).size
            #expect(content.width == SettingsView.windowWidth)
            #expect(content.height == SettingsView.windowHeight)
        }
    }

    @Test("a saved frame that hangs off the screen is replaced by a centered one")
    func offScreenSavedFrameIsReplaced() throws {
        let screens = NSScreen.screens.map(\.visibleFrame)
        try #require(!screens.isEmpty)
        let key = "NSWindow Frame \(AppKitSettingsWindow.frameAutosaveName)"
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: key)
        defer {
            if let previous { defaults.set(previous, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
        // The frame found on the user's Mac: the bottom edge lies 531 pt below the screen.
        defaults.set("282 -531 950 632 0 0 1512 949 ", forKey: key)
        try withSettingsWindow { handle in
            let frame = handle.window.frame
            #expect(AppKitSettingsWindow.isFullyVisible(frame, in: screens))
        }
    }
}
