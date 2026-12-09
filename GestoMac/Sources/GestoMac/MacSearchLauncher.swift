import AppKit
import GestoCore

/// Starts what the user picked in the search menu (issue #229). Faked in tests.
@MainActor
protocol SearchLaunching: AnyObject {
    /// `sourceElement` is the focused element the selection was read from. Typing never goes into it.
    func launch(_ selection: SearchMenuSelection, sourceElement: AXUIElement?)
    /// Drops typing that is still waiting for Spotlight or Finder to be ready.
    func cancelPendingTyping()
}

/// Opens web searches in the default browser, and opens Spotlight or the Finder search window and types
/// the query into it (issue #229). Text is typed only into a focused search field of that app; in any
/// other case nothing is typed and the system beep tells the user. The query and URLs are never logged.
@MainActor
final class MacSearchLauncher: SearchLaunching {
    /// Spotlight accepts typed text about 150 ms after the shortcut (spike 0b); 350 ms leaves margin.
    static let spotlightTypingDelay: Duration = .milliseconds(350)
    /// The Finder search field is focused about 250 ms after the shortcut (spike 0b); 700 ms is a safe bound.
    static let finderTypingDelay: Duration = .milliseconds(700)

    private let openURL: @MainActor (URL) -> Bool
    private let postShortcut: @MainActor (ActionShortcut) -> Void
    private let typer: any TextTyper
    private let focusedField: any FocusedFieldInspecting
    private let timer: any OneShotTimer
    private let onFailure: @MainActor () -> Void

    init(
        openURL: @escaping @MainActor (URL) -> Bool = { NSWorkspace.shared.open($0) },
        postShortcut: @escaping @MainActor (ActionShortcut) -> Void = { MacShortcutActionPerformer.post($0) },
        typer: any TextTyper,
        focusedField: any FocusedFieldInspecting,
        timer: any OneShotTimer,
        onFailure: @escaping @MainActor () -> Void = { NSSound.beep() }
    ) {
        self.openURL = openURL
        self.postShortcut = postShortcut
        self.typer = typer
        self.focusedField = focusedField
        self.timer = timer
        self.onFailure = onFailure
    }

    func launch(_ selection: SearchMenuSelection, sourceElement: AXUIElement?) {
        // A new launch replaces typing that a previous Spotlight or Finder launch still waits for.
        timer.cancel()
        switch selection.entry.target {
        case .web(let engine):
            guard let url = engine.url(for: selection.query), openURL(url) else {
                onFailure()
                return
            }
        case .spotlight:
            guard let shortcut = ActionShortcut.shortcut(for: GestureAction.spotlight) else {
                onFailure()
                return
            }
            postShortcut(shortcut)
            scheduleTyping(selection.query.text, into: .spotlight, source: sourceElement, after: Self.spotlightTypingDelay)
        case .finder:
            postShortcut(ActionShortcut.finderSearchWindow)
            scheduleTyping(selection.query.text, into: .finderSearch, source: sourceElement, after: Self.finderTypingDelay)
        }
    }

    func cancelPendingTyping() {
        timer.cancel()
    }

    private func scheduleTyping(
        _ text: String,
        into rule: TypingTargetRule,
        source: AXUIElement?,
        after delay: Duration
    ) {
        timer.schedule(after: delay) { [weak self] in
            self?.typeIfFocused(text, into: rule, source: source)
        }
    }

    /// Types only if the focused field is a search field of the target app at this moment, and it is not
    /// the element the selection was read from (issue #229): a typed query must never replace the selection.
    /// Fails closed: without a known source element, or without a readable focused element, nothing is typed.
    private func typeIfFocused(_ text: String, into rule: TypingTargetRule, source: AXUIElement?) {
        guard let field = focusedField.focusedField(), rule.accepts(field),
              let source, let focused = focusedField.focusedElement(), !CFEqual(source, focused) else {
            onFailure()
            return
        }
        typer.type(text)
    }
}
