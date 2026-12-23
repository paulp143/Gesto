import GestoCore

/// Host and path of the page that a browser shows (issue #336). Transient: never stored, never logged. Query and
/// fragment of the address are dropped when it is read, so they never get beyond `init(uri:)`.
public struct PageAddress: Equatable, Sendable {
    /// The longest path that is passed on; a longer one is dropped, as `BlockedLinks` would not compare it anyway.
    public static let maximumPathBytes = 8192
    /// The longest host name (RFC 1035).
    public static let maximumHostBytes = 255

    /// Lower case, as `DisabledSites.normalize(host:)` gives it. IPv6 literals without brackets.
    public let host: String
    /// As the browser reports it (percent-encoded), `""` for the root page.
    public let path: String

    public init(host: String, path: String) {
        self.host = host
        self.path = path
    }

    /// `nil` unless `uri` is an http or https address with a host that normalizes. The userinfo, the port, the query
    /// and the fragment are not kept. A path above `maximumPathBytes` is dropped, the host stays: the domain is
    /// still known, and a link is only ever blocked for a path that was read.
    public init?(uri: String) {
        let bytes = Array(uri.utf8)
        guard let schemeEnd = Self.schemeEnd(of: bytes) else { return nil }
        let rest = bytes[schemeEnd...]
        let authorityEnd = rest.firstIndex { $0 == UInt8(ascii: "/") || $0 == UInt8(ascii: "?") || $0 == UInt8(ascii: "#") }
            ?? rest.endIndex
        let afterAuthority = rest[authorityEnd...]
        let pathEnd = afterAuthority.firstIndex { $0 == UInt8(ascii: "?") || $0 == UInt8(ascii: "#") } ?? afterAuthority.endIndex
        let path = afterAuthority[..<pathEnd]
        // Spaces, control characters and backslashes never belong to the host or the path that a browser reports. The
        // query and the fragment are not looked at: they are dropped, and they may hold anything.
        let isUnfit: (UInt8) -> Bool = { $0 <= 0x20 || $0 == 0x7F || $0 == UInt8(ascii: "\\") }
        guard !rest[..<authorityEnd].contains(where: isUnfit), !path.contains(where: isUnfit) else { return nil }
        var authority = rest[..<authorityEnd]
        if let at = authority.lastIndex(of: UInt8(ascii: "@")) { authority = authority[authority.index(after: at)...] }
        guard let hostText = Self.hostText(of: authority),
              hostText.utf8.count <= Self.maximumHostBytes,
              let host = DisabledSites.normalize(host: hostText) else { return nil }
        self.host = host
        self.path = path.count > Self.maximumPathBytes ? "" : String(decoding: path, as: UTF8.self)
    }

    /// The index after "http://" or "https://" (the scheme in any case), `nil` for anything else.
    private static func schemeEnd(of bytes: [UInt8]) -> Int? {
        for scheme in ["http://", "https://"] {
            let expected = Array(scheme.utf8)
            guard bytes.count >= expected.count else { continue }
            let matches = zip(bytes, expected).allSatisfy { actual, wanted in
                (actual >= UInt8(ascii: "A") && actual <= UInt8(ascii: "Z") ? actual + 0x20 : actual) == wanted
            }
            if matches { return expected.count }
        }
        return nil
    }

    /// The host of an authority without userinfo: a name, an IPv4 address or an IPv6 literal in brackets, with the
    /// port cut off. `nil` if it is empty.
    private static func hostText(of authority: ArraySlice<UInt8>) -> String? {
        guard !authority.isEmpty else { return nil }
        if authority.first == UInt8(ascii: "[") {
            guard let close = authority.firstIndex(of: UInt8(ascii: "]")) else { return nil }
            return String(decoding: authority[...close], as: UTF8.self)
        }
        let end = authority.firstIndex(of: UInt8(ascii: ":")) ?? authority.endIndex
        guard end > authority.startIndex else { return nil }
        return String(decoding: authority[..<end], as: UTF8.self)
    }
}

/// One object on the accessibility bus: the name of the bus connection of its app and its object path.
public struct AtspiNodeRef: Hashable, Sendable {
    public let bus: String
    public let path: String

    public init(bus: String, path: String) {
        self.bus = bus
        self.path = path
    }
}

public enum AtspiFailure: Error, Equatable, Sendable {
    /// The call failed, timed out or was refused.
    case unavailable
}

public enum AtspiResult<Value: Sendable>: Sendable {
    case success(Value)
    case failure(AtspiFailure)
}

/// The state bits that the query reads: `AtspiStateType` of the accessibility interface.
public enum AtspiState {
    public static let active: UInt64 = 1 << 1
    public static let showing: UInt64 = 1 << 25
}

/// What the page query needs from the accessibility bus. Every call is asynchronous and answers once, on the thread
/// that asked; an answer after `cancel` of the query is ignored. The real backend is in the agent, a fake one in the
/// tests. There is deliberately no call for the text of a node: normal entries return their content in plain text.
public protocol AtspiBackend: AnyObject {
    /// The registry root, whose children are the applications.
    var root: AtspiNodeRef { get }
    /// `timeoutMilliseconds`: after that long without an answer the call fails. The calls to the apps that are only
    /// looked at for their windows are short, so an app that hangs costs little; it is asked at the same time as the
    /// others.
    func children(of node: AtspiNodeRef, timeoutMilliseconds: Int, completion: @escaping (AtspiResult<[AtspiNodeRef]>) -> Void)
    func roleName(of node: AtspiNodeRef, completion: @escaping (AtspiResult<String>) -> Void)
    func state(of node: AtspiNodeRef, timeoutMilliseconds: Int, completion: @escaping (AtspiResult<UInt64>) -> Void)
    /// The attribute `URI` of a document node; `nil` if it has none or an empty one.
    func uri(of node: AtspiNodeRef, completion: @escaping (AtspiResult<String?>) -> Void)
    /// Wakes the tree of an app: Chromium builds it only once something asks for it (the relations of the window).
    func touch(_ node: AtspiNodeRef, completion: @escaping (AtspiResult<Void>) -> Void)
}

extension AtspiBackend {
    func children(of node: AtspiNodeRef, completion: @escaping (AtspiResult<[AtspiNodeRef]>) -> Void) {
        children(of: node, timeoutMilliseconds: AtspiPageQuery.callMilliseconds, completion: completion)
    }

    func state(of node: AtspiNodeRef, completion: @escaping (AtspiResult<UInt64>) -> Void) {
        state(of: node, timeoutMilliseconds: AtspiPageQuery.callMilliseconds, completion: completion)
    }
}

/// One read of the page in the active window: the active window among the applications, then the document in it.
/// Every failure and every doubt ends as "no page", so a failed read never takes gestures away. A limit or the
/// deadline ends the read with the page found so far if it is exactly one web page, and with "no page" otherwise.
///
/// What is read: the children of the registry and of the applications, the state of the windows, the role name of
/// the nodes below the active window up to the document, the state of that document and its attribute `URI`. With a
/// menu in front or no active window, the page read before is checked by the way to it, or its window is read.
/// Nothing is opened below a document (so nothing of a page is read), nor below an entry, a password field or the
/// bars of the browser, and no node is ever asked for its text.
public final class AtspiPageQuery {
    /// Nodes whose role is read, over all walks of one query. The tree of a browser window has about 100 nodes down to
    /// the document, and more with many tabs, so the limit is generous; the deadline is the real bound.
    public static let maximumNodes = 400
    public static let maximumDepth = 10
    /// Calls to the tree of the window that are under way at the same time.
    public static let maximumConcurrentCalls = 16
    /// Of the applications and windows of other apps, which are only looked at for being active.
    public static let maximumApplications = 64
    public static let maximumWindows = 128
    /// The agent cancels a query that is not done by then.
    public static let deadlineMilliseconds = 300
    /// A call about the tree of the window that is read.
    public static let callMilliseconds = 300
    /// A call to an app that is only looked at for its windows: shorter, so a frozen app costs this much once, not
    /// the whole deadline, and the apps are asked at the same time.
    public static let scanMilliseconds = 100

    /// Nodes that are never opened: what the user types into, and the bars with the address and the tabs.
    private static let closedRoles: Set<String> = ["password text", "entry", "page tab list", "tool bar", "menu bar"]
    private static let documentRole = "document web"

    private let backend: any AtspiBackend
    private var completion: ((PageAddress?) -> Void)?
    private var isFinished = false
    /// Replies that arrive while a step still runs are queued, in order, so a backend that answers at once does not
    /// nest the steps one inside the other.
    private var steps: [() -> Void] = []
    private var isRunning = false

    /// The app that held the window of the last page that was found, asked first. Set by the owner.
    private let preferredBus: String?
    /// The app that holds the window of the page that this query found.
    public private(set) var successfulBus: String?
    private var activeWindows: [AtspiNodeRef] = []

    /// Why a read ended, with counts and nothing else: no address, no name, no text. Only for the diagnostic line
    /// that the test switch of the agent prints, and for the tests.
    public struct Outcome: Equatable, Sendable {
        /// `registry`, `no-active-window`, `no-document`, `walk-ended`, `node-limit`, `window-below`, `path-check`, `deadline` or
        /// `cancelled`.
        public let reason: String
        public let activeWindows: Int
        public let nodesRead: Int
        public let webPages: Int
    }

    /// `nil` until the read has ended.
    public private(set) var outcome: Outcome?

    private var nodesRead = 0
    private var sawDocument = false
    /// The web pages of the shown documents found so far.
    private var pages: [PageAddress] = []
    /// The document node of each page in `pages`.
    private var pageDocuments: [AtspiNodeRef] = []
    /// What a quick check needs: the window, the document and the address of the page that this read found. `nil`
    /// unless the read ended with a page.
    public private(set) var snapshot: AtspiPageSnapshot?
    /// Whether a quick check can confirm this page later.
    public var canBeConfirmed: Bool { snapshot != nil && windowBelow == nil }
    /// The window of the page read before, while it is read because no active window holds a document. A quick check
    /// would fail there (it is not the active window), so its page is not one to confirm.
    private var windowBelow: AtspiNodeRef?
    private var didTouch = false
    /// A document is being read (its state or address was asked for and not answered yet).
    private var documentsOpen = 0
    /// A document could not be read: the state or the address call failed.
    private var isDoubtful = false

    /// The page read before, which a menu or a moment without a document may keep (`keepPreviousPage`).
    private let previous: AtspiPageSnapshot?
    /// The tree as far as it was read: the parent of every node below a window, and the children of every node that
    /// was opened. Kept only while this read runs.
    private var parentOfNode: [AtspiNodeRef: AtspiNodeRef] = [:]
    private var childrenOfNode: [AtspiNodeRef: [AtspiNodeRef]] = [:]
    /// The windows of the current walk and every node placed under them: a node is placed once, so a child that was
    /// seen before (a cycle in the tree of a broken app) is not placed again and the walk cannot loop.
    private var knownNodes: Set<AtspiNodeRef> = []
    /// Every document that is shown, a web page or not.
    private var shownDocuments: [AtspiNodeRef] = []
    /// The check by the way to the document, while it runs.
    private var pathCheck: AtspiPageConfirmation?

    /// `preferredBus`: the bus name of the app that held the page last time. If its window is the active one, the
    /// other apps are not asked at all. `previous`: the page of the last read that found one.
    public init(backend: any AtspiBackend, preferredBus: String? = nil, previous: AtspiPageSnapshot? = nil) {
        self.backend = backend
        self.preferredBus = preferredBus
        self.previous = previous
    }

    /// Starts the read; `completion` runs once, with the page or with `nil`.
    public func start(_ completion: @escaping (PageAddress?) -> Void) {
        guard self.completion == nil, !isFinished else { return }
        self.completion = completion
        run { [self] in
            backend.children(of: backend.root) { result in
                self.answered {
                    guard case .success(let found) = result else { return self.finish(nil, because: "registry") }
                    self.scanApplications(Array(found.prefix(Self.maximumApplications)))
                }
            }
        }
    }

    /// Ends the read at once with `nil`; late answers change nothing and start no further call.
    public func cancel() {
        finish(nil, because: "cancelled")
    }

    /// The time is up: ends the read at once with the page found so far if it is exactly one, otherwise with `nil`.
    /// A page that was found before a slow part of the tree held the read up is not thrown away.
    public func expire() {
        finishWithPages(because: "deadline")
    }

    // MARK: Finding the active window

    /// The app of the last page first, alone: if its window is the active one, no other app is asked, so a frozen one
    /// cannot hold the read up. Otherwise all the others are asked at the same time.
    private func scanApplications(_ applications: [AtspiNodeRef]) {
        var others = applications
        if let preferredBus, let index = others.firstIndex(where: { $0.bus == preferredBus }) {
            let preferred = others.remove(at: index)
            return scan([preferred], timeoutMilliseconds: Self.scanMilliseconds) { found, missed in
                if found.count == 1 { return self.decide(found) }
                self.scan(others, timeoutMilliseconds: Self.scanMilliseconds) { more, alsoMissed in
                    self.decideOrAskAgain(found + more, unanswered: missed + alsoMissed)
                }
            }
        }
        scan(others, timeoutMilliseconds: Self.scanMilliseconds, then: decideOrAskAgain)
    }

    /// No active window, and some apps did not answer in the short time of the scan: they are asked once more, with
    /// the longer time of a call (the deadline of the whole read still holds). A browser that is slow to answer the
    /// first time after it started would otherwise be skipped, and its window never found.
    private func decideOrAskAgain(_ active: [AtspiNodeRef], unanswered: [AtspiNodeRef]) {
        guard active.isEmpty, !unanswered.isEmpty else { return decide(active) }
        scan(unanswered, timeoutMilliseconds: Self.callMilliseconds) { found, _ in self.decide(found) }
    }

    /// No active window is a doubt. Several active windows (a menu besides its window, or an app that keeps the
    /// state) are all read: exactly one web page among all of them is the page.
    private func decide(_ active: [AtspiNodeRef]) {
        activeWindows = active
        guard !active.isEmpty else {
            // A menu closed and the window has not taken over yet: a change to another app comes from the daemon.
            return previous == nil ? finish(nil, because: "no-active-window") : keepPreviousPage()
        }
        startWalk()
    }

    /// The active windows among the windows of `applications`, and the applications that did not answer (their windows
    /// or the state of one of them). All the calls go out at once, each with `timeoutMilliseconds`: an app that does
    /// not answer is left out when its time is up, and costs no more than that.
    private func scan(
        _ applications: [AtspiNodeRef], timeoutMilliseconds: Int,
        then done: @escaping (_ active: [AtspiNodeRef], _ unanswered: [AtspiNodeRef]) -> Void
    ) {
        guard !applications.isEmpty else { return done([], []) }
        var windowsOfApplication = [[AtspiNodeRef]](repeating: [], count: applications.count)
        var didAnswer = [Bool](repeating: false, count: applications.count)
        var waiting = applications.count
        for (index, application) in applications.enumerated() {
            backend.children(of: application, timeoutMilliseconds: timeoutMilliseconds) { result in
                self.answered {
                    if case .success(let found) = result {
                        windowsOfApplication[index] = found
                        didAnswer[index] = true
                    }
                    waiting -= 1
                    guard waiting == 0 else { return }
                    var owners: [Int] = []
                    for (owner, windows) in windowsOfApplication.enumerated() { owners += windows.map { _ in owner } }
                    let windows = Array(windowsOfApplication.joined())
                    let limit = min(windows.count, Self.maximumWindows)
                    self.probe(Array(windows.prefix(limit)), timeoutMilliseconds: timeoutMilliseconds) { active, failed in
                        for window in failed { didAnswer[owners[window]] = false }
                        let missed = zip(applications, didAnswer).filter { !$0.1 }.map { $0.0 }
                        done(active, missed)
                    }
                }
            }
        }
    }

    /// Which of `windows` is active, asked at the same time; the indexes of the windows whose state was not answered.
    private func probe(
        _ windows: [AtspiNodeRef], timeoutMilliseconds: Int,
        then done: @escaping (_ active: [AtspiNodeRef], _ failed: [Int]) -> Void
    ) {
        guard !windows.isEmpty else { return done([], []) }
        var isActive = [Bool](repeating: false, count: windows.count)
        var failed: [Int] = []
        var waiting = windows.count
        for (index, window) in windows.enumerated() {
            backend.state(of: window, timeoutMilliseconds: timeoutMilliseconds) { result in
                self.answered {
                    switch result {
                    case .success(let bits): if bits & AtspiState.active != 0 { isActive[index] = true }
                    case .failure: failed.append(index)
                    }
                    waiting -= 1
                    guard waiting == 0 else { return }
                    done(zip(windows, isActive).filter { $0.1 }.map { $0.0 }, failed)
                }
            }
        }
    }

    // MARK: Finding the document

    private func startWalk() {
        expandLevel(activeWindows, depth: 0)
    }

    /// The tree is read level by level, all the nodes of a level at the same time (up to `maximumConcurrentCalls`):
    /// one call after the other made a window of 100 nodes cost the whole deadline. First the children of `parents`,
    /// which are on `depth`, then the roles of those children.
    private func expandLevel(_ parents: [AtspiNodeRef], depth: Int) {
        if depth == 0 { knownNodes = [] }
        var childrenOfParent = [[AtspiNodeRef]](repeating: [], count: parents.count)
        forEachConcurrently(parents.count, { index, done in
            self.backend.children(of: parents[index]) { result in
                if case .success(let found) = result { childrenOfParent[index] = found }
                done()
            }
        }, then: {
            self.knownNodes.formUnion(parents)
            var placed: [AtspiNodeRef] = []
            for (parent, children) in zip(parents, childrenOfParent) {
                self.childrenOfNode[parent] = children
                for child in children where !self.knownNodes.contains(child) {
                    self.knownNodes.insert(child)
                    self.parentOfNode[child] = parent
                    placed.append(child)
                }
            }
            self.readLevel(placed, depth: depth + 1)
        })
    }

    /// The roles of `found`, which are on `depth`: documents are read, closed nodes and nodes at the depth limit are
    /// not opened, the others are the parents of the next level. More nodes than the limit allows end the walk after
    /// this level, with the page found so far if it is the only one.
    private func readLevel(_ found: [AtspiNodeRef], depth: Int) {
        let nodes = Array(found.prefix(max(0, Self.maximumNodes - nodesRead)))
        let isCut = nodes.count < found.count
        nodesRead += nodes.count
        var roles = [String?](repeating: nil, count: nodes.count)
        forEachConcurrently(nodes.count, { index, done in
            self.backend.roleName(of: nodes[index]) { result in
                if case .success(let role) = result { roles[index] = role }
                done()
            }
        }, then: {
            var documents: [AtspiNodeRef] = []
            var following: [AtspiNodeRef] = []
            for (node, role) in zip(nodes, roles) {
                guard let role else { continue }
                if role == Self.documentRole {
                    documents.append(node)
                } else if !Self.closedRoles.contains(role) && depth < Self.maximumDepth {
                    following.append(node)
                }
            }
            if !documents.isEmpty { self.sawDocument = true }
            self.readDocuments(documents) {
                if isCut { return self.finishWithPages(because: "node-limit") }
                following.isEmpty ? self.walkEnded() : self.expandLevel(following, depth: depth)
            }
        })
    }

    /// Every shown document is looked at: DevTools or a side panel is one too. A document that is not shown belongs to
    /// a tab in the background. What is no web page (devtools://, chrome-extension://, no address) is skipped.
    private func readDocuments(_ documents: [AtspiNodeRef], then done: @escaping () -> Void) {
        forEachConcurrently(documents.count, { index, finished in
            self.documentsOpen += 1
            let closeDocument = {
                self.documentsOpen -= 1
                finished()
            }
            self.backend.state(of: documents[index]) { result in
                guard case .success(let bits) = result else {
                    // Whether it is shown is not known: it could be a second page.
                    self.isDoubtful = true
                    return closeDocument()
                }
                guard bits & AtspiState.showing != 0 else { return closeDocument() }
                self.shownDocuments.append(documents[index])
                self.backend.uri(of: documents[index]) { reply in
                    switch reply {
                    case .success(let uri?):
                        if let page = PageAddress(uri: uri) {
                            self.pages.append(page)
                            self.pageDocuments.append(documents[index])
                        }
                    case .success(nil): break
                    case .failure: self.isDoubtful = true
                    }
                    closeDocument()
                }
            }
        }, then: done)
    }

    /// Runs `start` for 0..<`count`, at most `maximumConcurrentCalls` unfinished at a time, and `then` when all have
    /// called their `done`. A `done` after the end of the query does nothing.
    private func forEachConcurrently(
        _ count: Int, _ start: @escaping (Int, @escaping () -> Void) -> Void, then: @escaping () -> Void
    ) {
        guard count > 0 else { return then() }
        var next = 0
        var finished = 0
        func launch() {
            while next < count && next - finished < Self.maximumConcurrentCalls {
                let index = next
                next += 1
                start(index) {
                    self.answered {
                        finished += 1
                        if finished == count { then() } else { launch() }
                    }
                }
            }
        }
        launch()
    }

    /// Exactly one web page among the shown documents is the page; none or several is a doubt.
    /// A shown document whose state or address could not be read, or that has not answered by the end of the time,
    /// is a doubt as well: it could be a second page.
    private func finishWithPages(because reason: String) {
        var isSure = pages.count == 1 && !isDoubtful && documentsOpen == 0
        // With several active windows any shown document in another window is a doubt, also one that is no web page:
        // that window may be the one in front, and the one with the page only says that it is active. Documents beside
        // the page in its own window (DevTools) stay allowed.
        if isSure, windowBelow == nil, activeWindows.count > 1 {
            let own = window(of: pageDocuments[0])
            isSure = !shownDocuments.contains { window(of: $0) != own }
        }
        if isSure {
            snapshot = AtspiPageSnapshot(
                window: window(of: pageDocuments[0]), document: pageDocuments[0], address: pages[0],
                path: path(to: pageDocuments[0])
            )
        }
        finish(isSure ? pages[0] : nil, because: reason)
    }

    /// The window above `node`. A node that was already passed ends the climb, so a cycle in the map cannot loop.
    private func window(of node: AtspiNodeRef) -> AtspiNodeRef {
        var current = node
        var passed: Set<AtspiNodeRef> = [node]
        while let parent = parentOfNode[current], passed.insert(parent).inserted { current = parent }
        return current
    }

    /// From the window down to the parent of `document`. Stops at a node that was already passed, as `window(of:)`.
    private func path(to document: AtspiNodeRef) -> [AtspiPathStep] {
        var steps: [AtspiPathStep] = []
        var current = document
        var passed: Set<AtspiNodeRef> = [document]
        while let parent = parentOfNode[current], passed.insert(parent).inserted {
            steps.append(AtspiPathStep(node: parent, children: childrenOfNode[parent] ?? []))
            current = parent
        }
        return steps.reversed()
    }

    /// The walk found no (shown) document. Chromium fills its tree only after something asked for it, so the
    /// window is asked once and read again. A tree that stays empty is no page.
    private func walkEnded() {
        if windowBelow != nil { return finishWithPages(because: "window-below") }
        if sawDocument { return finishWithPages(because: "walk-ended") }
        // A menu of the browser whose page may be kept is not touched and walked a second time.
        let isMenu = previous.map { kept in activeWindows.contains { $0.bus == kept.window.bus } } ?? false
        guard !didTouch, !isMenu else { return keepPreviousPage() }
        didTouch = true
        let windows = activeWindows
        forEachConcurrently(windows.count, { index, done in
            self.backend.touch(windows[index]) { _ in done() }
        }, then: {
            self.startWalk()
        })
    }

    /// No active window holds a document, or none is active. If the active windows include one of the app of the page
    /// to keep (the context menu that a right click opens, with its submenus: windows of their own, whose role is that
    /// of any window), or there is none, the page read before is looked at again: first by the way to it
    /// (`AtspiPageConfirmation.Kind.path`), and only if that does not confirm it, the window of that page is read in
    /// full, as if it were the active one. What is shown there then counts, also another page than before; none or
    /// several is no page. Asking only the old document would not do: it can still say that it is shown after another
    /// page took its place, but then the way to it has changed. Limit and deadline hold for the whole read. Whether a
    /// page may be kept at all is decided by the caller, which passes `previous` only while the window in front did
    /// not change.
    private func keepPreviousPage() {
        guard let previous, activeWindows.isEmpty || activeWindows.contains(where: { $0.bus == previous.window.bus }) else {
            return finish(nil, because: "no-document")
        }
        windowBelow = previous.window
        let check = AtspiPageConfirmation(backend: backend, snapshot: previous, kind: .path)
        pathCheck = check
        check.start { confirmed in
            self.answered {
                self.pathCheck = nil
                guard confirmed else { return self.expandLevel([previous.window], depth: 0) }
                self.snapshot = previous
                self.finish(previous.address, because: "path-check")
            }
        }
    }

    // MARK: Running

    private func finish(_ page: PageAddress?, because reason: String) {
        guard !isFinished else { return }
        isFinished = true
        outcome = Outcome(
            reason: reason, activeWindows: activeWindows.count, nodesRead: nodesRead, webPages: pages.count
        )
        steps = []
        pathCheck?.cancel()
        pathCheck = nil
        // The app of the window that holds the page, also when a window of another app says it is active.
        if page != nil { successfulBus = snapshot?.window.bus }
        let done = completion
        completion = nil
        done?(page)
    }

    /// A reply of the backend: ignored after the end, otherwise run as the next step.
    private func answered(_ step: @escaping () -> Void) {
        guard !isFinished else { return }
        run(step)
    }

    private func run(_ step: @escaping () -> Void) {
        steps.append(step)
        guard !isRunning else { return }
        isRunning = true
        while !steps.isEmpty {
            steps.removeFirst()()
        }
        isRunning = false
    }
}
