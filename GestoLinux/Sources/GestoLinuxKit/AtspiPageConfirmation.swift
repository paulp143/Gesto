/// One node on the way from the window of a page down to its document, with its children at the time of the read.
public struct AtspiPathStep: Equatable, Sendable {
    public let node: AtspiNodeRef
    public let children: [AtspiNodeRef]

    public init(node: AtspiNodeRef, children: [AtspiNodeRef]) {
        self.node = node
        self.children = children
    }
}

/// What a check needs of the page that a full read found: the window, the document in it, the address of the page and
/// the way from the window to the document. Nothing else of the page is kept, and nothing of this is stored beyond
/// the watch.
public struct AtspiPageSnapshot: Equatable, Sendable {
    public let window: AtspiNodeRef
    public let document: AtspiNodeRef
    public let address: PageAddress
    /// From the window down to the parent of the document.
    public let path: [AtspiPathStep]

    public init(window: AtspiNodeRef, document: AtspiNodeRef, address: PageAddress, path: [AtspiPathStep] = []) {
        self.window = window
        self.document = document
        self.address = address
        self.path = path
    }
}

/// A check of the page that was read last instead of a whole read: after an event that only reports a new title
/// (`PageWatchState.nameEvent`, kind `activeWindow`, three calls), and for a recheck, a menu or a moment without an
/// active window (kind `path`: the children of every node from the window to the document, the state of the document
/// and its address, asked at the same time, about ten calls instead of a few hundred). The document is still shown and
/// its `URI` still gives the same host and path. In the recorded trees only the document of the active tab is in the
/// tree, so another tab takes the document off the way. A second document that appears beside the way is not seen: the
/// page confirmed is still shown, so at most a block lasts, never a page that is gone. It can only confirm. Every failure, every
/// time-out and every difference counts as "not confirmed", and the caller then reads in full, so the check never
/// claims anything new: a second document, a window that was exchanged or a changed address are all found by the
/// full read that follows.
public final class AtspiPageConfirmation {
    private let backend: any AtspiBackend
    private let snapshot: AtspiPageSnapshot
    private let kind: Kind
    private var completion: ((Bool) -> Void)?
    private var isFinished = false
    private var isConfirmed = true
    private var waiting = 3

    public enum Kind: Sendable {
        /// The window is the active one, the document is shown and the address is the same.
        case activeWindow
        /// Without the window state (a menu may be the active one): the way from the window to the document is
        /// unchanged, the document is shown and the address is the same.
        case path
        /// As `path`, and the window of the page is the active one: what the state machine may confirm a page with.
        /// The way alone holds for a window in the background as well, so it only counts inside a read, after the
        /// scan for the active window.
        case activePath
    }

    public init(backend: any AtspiBackend, snapshot: AtspiPageSnapshot, kind: Kind = .activeWindow) {
        self.backend = backend
        self.snapshot = snapshot
        self.kind = kind
    }

    /// Asks the questions; `completion` runs once, `true` only if all agree.
    public func start(_ completion: @escaping (Bool) -> Void) {
        guard self.completion == nil, !isFinished else { return }
        self.completion = completion
        switch kind {
        case .activeWindow:
            waiting = 3
            backend.state(of: snapshot.window) { result in
                if case .success(let bits) = result, bits & AtspiState.active != 0 { self.answered(true) } else { self.answered(false) }
            }
        case .path, .activePath:
            // Without a way to the document there is nothing to check it by.
            guard !snapshot.path.isEmpty else { return finish(false) }
            waiting = 2 + snapshot.path.count
            if kind == .activePath {
                waiting += 1
                backend.state(of: snapshot.window) { result in
                    if case .success(let bits) = result, bits & AtspiState.active != 0 { self.answered(true) } else { self.answered(false) }
                }
            }
            // Every node on the way still holds the next one, the last one the document. Lists beside the way change
            // (opening a menu changes the number of nodes), so they are not compared; a tab or a part of the page
            // that left its place breaks the way.
            for (index, step) in snapshot.path.enumerated() {
                let next = index + 1 < snapshot.path.count ? snapshot.path[index + 1].node : snapshot.document
                backend.children(of: step.node) { result in
                    if case .success(let found) = result, found.contains(next) { self.answered(true) } else { self.answered(false) }
                }
            }
        }
        backend.state(of: snapshot.document) { result in
            if case .success(let bits) = result, bits & AtspiState.showing != 0 { self.answered(true) } else { self.answered(false) }
        }
        backend.uri(of: snapshot.document) { result in
            if case .success(let uri?) = result, PageAddress(uri: uri) == self.snapshot.address {
                self.answered(true)
            } else {
                self.answered(false)
            }
        }
    }

    /// Ends the check without an answer (the watch was closed, or a new read starts).
    public func cancel() {
        isFinished = true
        completion = nil
    }

    /// The time is up: not confirmed.
    public func expire() {
        finish(false)
    }

    private func answered(_ ok: Bool) {
        guard !isFinished else { return }
        if !ok { isConfirmed = false }
        waiting -= 1
        if !isConfirmed || waiting == 0 { finish(isConfirmed) }
    }

    private func finish(_ confirmed: Bool) {
        guard !isFinished else { return }
        isFinished = true
        let done = completion
        completion = nil
        done?(confirmed)
    }
}
