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
/// Every failure, every limit and every doubt ends as "no page", so a failed read never takes gestures away.
///
/// What is read: the children of the registry and of the applications, the state of the windows, the role name of
/// the nodes below the active window up to the document, the state of that document and its attribute `URI`.
/// Nothing is opened below a document (so nothing of a page is read), nor below an entry, a password field or the
/// bars of the browser, and no node is ever asked for its text.
public final class AtspiPageQuery {
    public static let maximumNodes = 120
    public static let maximumDepth = 10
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

    private var window: AtspiNodeRef?
    private var queue: [(node: AtspiNodeRef, depth: Int)] = []
    private var queueIndex = 0
    private var nodesRead = 0
    private var sawDocument = false
    /// The web pages of the shown documents found so far.
    private var pages: [PageAddress] = []
    private var didTouch = false

    /// `preferredBus`: the bus name of the app that held the page last time. If its window is the active one, the
    /// other apps are not asked at all.
    public init(backend: any AtspiBackend, preferredBus: String? = nil) {
        self.backend = backend
        self.preferredBus = preferredBus
    }

    /// Starts the read; `completion` runs once, with the page or with `nil`.
    public func start(_ completion: @escaping (PageAddress?) -> Void) {
        guard self.completion == nil, !isFinished else { return }
        self.completion = completion
        run { [self] in
            backend.children(of: backend.root) { result in
                self.answered {
                    guard case .success(let found) = result else { return self.finish(nil) }
                    self.scanApplications(Array(found.prefix(Self.maximumApplications)))
                }
            }
        }
    }

    /// Ends the read at once with `nil`; late answers change nothing and start no further call.
    public func cancel() {
        finish(nil)
    }

    // MARK: Finding the active window

    /// The app of the last page first, alone: if its window is the active one, no other app is asked, so a frozen one
    /// cannot hold the read up. Otherwise all the others are asked at the same time.
    private func scanApplications(_ applications: [AtspiNodeRef]) {
        var others = applications
        if let preferredBus, let index = others.firstIndex(where: { $0.bus == preferredBus }) {
            let preferred = others.remove(at: index)
            return scan([preferred]) { found in
                if found.count == 1 { return self.decide(found) }
                self.scan(others) { self.decide(found + $0) }
            }
        }
        scan(others, then: decide)
    }

    /// Exactly one active window; none or several is a doubt.
    private func decide(_ active: [AtspiNodeRef]) {
        activeWindows = active
        active.count == 1 ? beginWalk(in: active[0]) : finish(nil)
    }

    /// The active windows among the windows of `applications`. All the calls go out at once, each with the short
    /// time of a scan: an app that does not answer is skipped when its time is up, and costs no more than that.
    private func scan(_ applications: [AtspiNodeRef], then done: @escaping ([AtspiNodeRef]) -> Void) {
        guard !applications.isEmpty else { return done([]) }
        var windowsOfApplication = [[AtspiNodeRef]](repeating: [], count: applications.count)
        var waiting = applications.count
        for (index, application) in applications.enumerated() {
            backend.children(of: application, timeoutMilliseconds: Self.scanMilliseconds) { result in
                self.answered {
                    if case .success(let found) = result { windowsOfApplication[index] = found }
                    waiting -= 1
                    guard waiting == 0 else { return }
                    self.probe(Array(windowsOfApplication.joined().prefix(Self.maximumWindows)), then: done)
                }
            }
        }
    }

    /// Which of `windows` is active, asked at the same time.
    private func probe(_ windows: [AtspiNodeRef], then done: @escaping ([AtspiNodeRef]) -> Void) {
        guard !windows.isEmpty else { return done([]) }
        var isActive = [Bool](repeating: false, count: windows.count)
        var waiting = windows.count
        for (index, window) in windows.enumerated() {
            backend.state(of: window, timeoutMilliseconds: Self.scanMilliseconds) { result in
                self.answered {
                    if case .success(let bits) = result, bits & AtspiState.active != 0 { isActive[index] = true }
                    waiting -= 1
                    guard waiting == 0 else { return }
                    done(zip(windows, isActive).filter { $0.1 }.map { $0.0 })
                }
            }
        }
    }

    // MARK: Finding the document

    private func beginWalk(in window: AtspiNodeRef) {
        self.window = window
        startWalk()
    }

    private func startWalk() {
        guard let window else { return finish(nil) }
        queue = []
        queueIndex = 0
        expand(window, depth: 0)
    }

    private func expand(_ node: AtspiNodeRef, depth: Int) {
        backend.children(of: node) { result in
            self.answered {
                if case .success(let found) = result { self.queue.append(contentsOf: found.map { ($0, depth + 1) }) }
                self.nextNode()
            }
        }
    }

    private func nextNode() {
        guard queueIndex < queue.count else { return walkEnded() }
        let (node, depth) = queue[queueIndex]
        queueIndex += 1
        nodesRead += 1
        guard nodesRead <= Self.maximumNodes else { return finish(nil) }
        backend.roleName(of: node) { result in
            self.answered {
                guard case .success(let role) = result else { return self.nextNode() }
                if role == Self.documentRole {
                    self.sawDocument = true
                    self.readDocument(node)
                } else if Self.closedRoles.contains(role) || depth >= Self.maximumDepth {
                    self.nextNode()
                } else {
                    self.expand(node, depth: depth)
                }
            }
        }
    }

    private func readDocument(_ node: AtspiNodeRef) {
        backend.state(of: node) { result in
            self.answered {
                // A document that is not shown belongs to a tab in the background.
                guard case .success(let bits) = result, bits & AtspiState.showing != 0 else { return self.nextNode() }
                self.backend.uri(of: node) { reply in
                    self.answered {
                        // Every shown document is looked at: DevTools or a side panel is one too. What is no web
                        // page (devtools://, chrome-extension://, no address) is skipped; the page is the only one.
                        if case .success(let uri?) = reply, let page = PageAddress(uri: uri) { self.pages.append(page) }
                        self.nextNode()
                    }
                }
            }
        }
    }

    /// The walk found no (shown) document. Chromium fills its tree only after something asked for it, so the
    /// window is asked once and read again. A tree that stays empty is no page.
    private func walkEnded() {
        // Exactly one web page among the shown documents is the page; none or several is a doubt.
        if sawDocument { return finish(pages.count == 1 ? pages[0] : nil) }
        guard !didTouch, let window else { return finish(nil) }
        didTouch = true
        backend.touch(window) { _ in
            self.answered { self.startWalk() }
        }
    }

    // MARK: Running

    private func finish(_ page: PageAddress?) {
        guard !isFinished else { return }
        isFinished = true
        steps = []
        if page != nil { successfulBus = window?.bus }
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
