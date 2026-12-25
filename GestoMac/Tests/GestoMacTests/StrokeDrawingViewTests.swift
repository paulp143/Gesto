import AppKit
import GestoCore
import SwiftUI
import Testing

@MainActor
private final class StrokeLog {
    struct Entry: Equatable {
        let phase: GestureDrawing.Phase
        let x: Double
        let y: Double
    }

    var entries: [Entry] = []
    var phases: [GestureDrawing.Phase] { entries.map(\.phase) }

    /// What the recognizer makes of the reported stroke.
    var lastUpdate: GestureDrawing.Update {
        var drawing = GestureDrawing(configuration: .default)
        var update = GestureDrawing.Update.none
        for entry in entries {
            update = drawing.handle(entry.phase, x: entry.x, y: entry.y)
        }
        return update
    }
}

/// Stands in for the window server's answer.
@MainActor
private final class TopmostWindow {
    var number: Int

    init(number: Int) {
        self.number = number
    }
}

/// A real window with the hosted drawing area, so events take the way of AppKit.
@MainActor
private struct Harness {
    let log = StrokeLog()
    let presence = GestureDialogPresence(isAppActive: { true }, primaryScreenHeight: { 0 })
    let window: NSWindow
    let view: StrokeDrawingView

    init(hint: String? = nil) throws {
        let log = log
        let area = StrokeDrawingArea(presence: presence, lineWidth: 4, color: nil, hint: hint) { phase, x, y in
            log.entries.append(StrokeLog.Entry(phase: phase, x: x, y: y))
        }
        let size = StrokeDrawingArea.size
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: area)
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        view = try #require(Self.drawingView(in: host))
    }

    private static func drawingView(in view: NSView) -> StrokeDrawingView? {
        if let found = view as? StrokeDrawingView { return found }
        return view.subviews.lazy.compactMap { drawingView(in: $0) }.first
    }

    /// `point` is in window coordinates (origin at the bottom left).
    func send(_ type: NSEvent.EventType, at point: NSPoint, flags: NSEvent.ModifierFlags = []) throws {
        let event = try #require(NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        window.sendEvent(event)
    }

    /// A downward stroke with the given event types.
    func stroke(
        down: NSEvent.EventType, dragged: NSEvent.EventType, up: NSEvent.EventType, flags: NSEvent.ModifierFlags = []
    ) throws {
        try send(down, at: NSPoint(x: 100, y: 180), flags: flags)
        try send(dragged, at: NSPoint(x: 100, y: 100), flags: flags)
        try send(dragged, at: NSPoint(x: 100, y: 20), flags: flags)
        try send(up, at: NSPoint(x: 100, y: 20), flags: flags)
    }

    func close() {
        window.close()
    }
}

@MainActor
@Suite("Stroke drawing area", .serialized)
struct StrokeDrawingViewTests {
    init() {
        // The test bundle has no host app; AppKit views need an application object.
        _ = NSApplication.shared
    }

    private let downward = GestureDrawing.Update.finished(.gesture(Gesture(.down)))

    @Test func aLeftDragDrawsDownwardAsDown() throws {
        let harness = try Harness()
        defer { harness.close() }
        try harness.stroke(down: .leftMouseDown, dragged: .leftMouseDragged, up: .leftMouseUp)
        #expect(harness.log.phases == [.began, .moved, .moved, .ended])
        #expect(harness.log.lastUpdate == downward)
    }

    @Test func aRightDragDraws() throws {
        let harness = try Harness()
        defer { harness.close() }
        try harness.stroke(down: .rightMouseDown, dragged: .rightMouseDragged, up: .rightMouseUp)
        #expect(harness.log.phases == [.began, .moved, .moved, .ended])
        #expect(harness.log.lastUpdate == downward)
    }

    @Test func aControlClickDragDraws() throws {
        let harness = try Harness()
        defer { harness.close() }
        try harness.stroke(down: .leftMouseDown, dragged: .leftMouseDragged, up: .leftMouseUp, flags: [.control])
        #expect(harness.log.phases == [.began, .moved, .moved, .ended])
        #expect(harness.log.lastUpdate == downward)
    }

    @Test func aMiddleButtonDragDraws() throws {
        let harness = try Harness()
        defer { harness.close() }
        let number = harness.window.windowNumber
        func send(_ type: CGEventType, y: CGFloat) throws {
            // The window sits at the screen origin, so window and AppKit screen coordinates agree.
            let height = try #require(NSScreen.screens.first).frame.maxY
            let cgEvent = try #require(CGEvent(
                mouseEventSource: nil, mouseType: type,
                mouseCursorPosition: CGPoint(x: harness.window.frame.minX + 100, y: height - harness.window.frame.minY - y),
                mouseButton: .center
            ))
            cgEvent.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(number))
            cgEvent.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(number))
            let event = try #require(NSEvent(cgEvent: cgEvent))
            #expect(event.buttonNumber == 2)
            harness.window.sendEvent(event)
        }
        try send(.otherMouseDown, y: 180)
        try send(.otherMouseDragged, y: 100)
        try send(.otherMouseDragged, y: 20)
        try send(.otherMouseUp, y: 20)
        #expect(harness.log.phases == [.began, .moved, .moved, .ended])
        #expect(harness.log.lastUpdate == downward)
    }

    @Test func aSecondButtonStartsANewStrokeAndTheFirstOneIsIgnored() throws {
        let harness = try Harness()
        defer { harness.close() }
        harness.view.handle(.began, button: 0, at: NSPoint(x: 10, y: 10))
        harness.view.handle(.began, button: 1, at: NSPoint(x: 50, y: 10))
        harness.view.handle(.moved, button: 0, at: NSPoint(x: 10, y: 90))
        harness.view.handle(.ended, button: 0, at: NSPoint(x: 10, y: 90))
        harness.view.handle(.moved, button: 1, at: NSPoint(x: 120, y: 10))
        harness.view.handle(.ended, button: 1, at: NSPoint(x: 120, y: 10))
        #expect(harness.log.phases == [.began, .began, .moved, .ended])
        #expect(harness.log.lastUpdate == .finished(.gesture(Gesture(.right))))
    }

    @Test func leavingTheWindowCancelsTheStrokeAndDetaches() throws {
        let harness = try Harness()
        defer { harness.close() }
        #expect(harness.presence.isFrontmost(at: GesturePoint(x: 0, y: 0, timestamp: 0)))
        harness.view.handle(.began, button: 0, at: NSPoint(x: 10, y: 10))
        harness.view.removeFromSuperview()
        #expect(harness.log.phases == [.began, .cancelled])
        #expect(!harness.presence.isFrontmost(at: GesturePoint(x: 0, y: 0, timestamp: 0)))
    }

    @Test func aHiddenAreaIsNotOnScreen() throws {
        let harness = try Harness()
        defer { harness.close() }
        #expect(harness.view.isOnScreen)
        harness.view.isHidden = true
        #expect(!harness.view.isOnScreen)
    }

    @Test func aPointIsTopmostOnlyInsideTheFieldAndWithoutAForeignWindowAbove() {
        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 600, height: 400), styleMask: [.borderless],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let view = StrokeDrawingView(presence: GestureDialogPresence(isAppActive: { false }, primaryScreenHeight: { 0 }))
        view.frame = NSRect(origin: NSPoint(x: 50, y: 50), size: StrokeDrawingArea.size)
        window.contentView?.addSubview(view)
        let topmost = TopmostWindow(number: window.windowNumber)
        view.windowNumber = { _ in topmost.number }
        let inside = window.convertPoint(toScreen: NSPoint(x: 60, y: 60))
        let besideTheField = window.convertPoint(toScreen: NSPoint(x: 20, y: 20))
        let outsideTheWindow = NSPoint(x: window.frame.maxX + 20, y: window.frame.maxY + 20)
        #expect(view.isTopmost(at: inside))
        #expect(!view.isTopmost(at: besideTheField))
        #expect(!view.isTopmost(at: outsideTheWindow))
        topmost.number = window.windowNumber + 1
        #expect(!view.isTopmost(at: inside))
    }

    @Test func theFirstClickIntoAnInactiveWindowDraws() throws {
        let harness = try Harness()
        defer { harness.close() }
        #expect(harness.view.acceptsFirstMouse(for: nil))
        #expect(!harness.view.mouseDownCanMoveWindow)
    }

    @Test func theHintOfTheEmptyFieldTakesNoEventsAndIsNoElementOfItsOwn() throws {
        let harness = try Harness(hint: "Draw here")
        defer { harness.close() }
        #expect(harness.view.hint == "Draw here")
        #expect(harness.view.subviews.isEmpty)
        #expect(harness.view.accessibilityChildren()?.isEmpty != false)
        try harness.stroke(down: .leftMouseDown, dragged: .leftMouseDragged, up: .leftMouseUp)
        #expect(harness.log.lastUpdate == downward)
    }
}
