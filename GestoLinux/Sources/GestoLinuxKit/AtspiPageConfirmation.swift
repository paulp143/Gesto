/// What a quick check needs of the page that a full read found: the active window, the document in it and the address
/// of the page. Nothing else of the page is kept, and nothing of this is stored beyond the watch.
public struct AtspiPageSnapshot: Equatable, Sendable {
    public let window: AtspiNodeRef
    public let document: AtspiNodeRef
    public let address: PageAddress

    public init(window: AtspiNodeRef, document: AtspiNodeRef, address: PageAddress) {
        self.window = window
        self.document = document
        self.address = address
    }
}

/// The check after an event that only reports a new title (`PageWatchState.nameEvent`): is the page that was read last
/// still the page? Three calls, asked at the same time: the window still has the state `ACTIVE`, the document still
/// has `SHOWING`, and its attribute `URI` still gives the same host and path. It can only confirm. Every failure, every
/// time-out and every difference counts as "not confirmed", and the caller then reads in full, so the check never
/// claims anything new: a second document, a window that was exchanged or a changed address are all found by the
/// full read that follows.
public final class AtspiPageConfirmation {
    private let backend: any AtspiBackend
    private let snapshot: AtspiPageSnapshot
    private var completion: ((Bool) -> Void)?
    private var isFinished = false
    private var isConfirmed = true
    private var waiting = 3

    public init(backend: any AtspiBackend, snapshot: AtspiPageSnapshot) {
        self.backend = backend
        self.snapshot = snapshot
    }

    /// Asks the three questions; `completion` runs once, `true` only if all three agree.
    public func start(_ completion: @escaping (Bool) -> Void) {
        guard self.completion == nil, !isFinished else { return }
        self.completion = completion
        backend.state(of: snapshot.window) { result in
            if case .success(let bits) = result, bits & AtspiState.active != 0 { self.answered(true) } else { self.answered(false) }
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
