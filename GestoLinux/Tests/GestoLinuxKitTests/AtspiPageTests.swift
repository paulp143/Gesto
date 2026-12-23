import Foundation
import Testing
@testable import GestoLinuxKit

/// The page reading of the agent (issue #336), without a bus. The two trees come from spike S4 and start at the node
/// "document web"; the way from the registry to the document with its state bits was recorded later in Brave (see
/// `Tests/Fixtures/atspi/README.md`). What was not recorded (the address in most tests, other windows, several tabs)
/// is built here and marked "harness".
@Suite("AT-SPI page")
struct AtspiPageTests {
    // MARK: Harness (not recorded)

    struct RecordedNode: Decodable {
        let role: String
        let children: [RecordedNode]?
    }

    /// An in-memory accessibility bus. Every call is logged. Answers come at once, unless `hangs` is set.
    final class FakeBackend: AtspiBackend {
        struct Entry {
            var role: String
            var state: UInt64 = 0
            var children: [AtspiNodeRef] = []
            var uri: String?
            var isSilent = false
            /// Never answers; the call fails only when the test lets its timeout run out (`frozen`).
            var isFrozen = false
            /// Answers only to a call with the time of a tree call (a browser slow to answer at first).
            var needsLongTimeout = false
            /// The state or the address of this node cannot be read (the call fails).
            var failsState = false
            var failsURI = false
            /// The address call of this node never answers until the test ends the time (`expire`).
            var isURIPending = false
        }

        enum Call: Equatable {
            case children(AtspiNodeRef), role(AtspiNodeRef), state(AtspiNodeRef), uri(AtspiNodeRef), touch(AtspiNodeRef)

            var node: AtspiNodeRef {
                switch self {
                case .children(let node), .role(let node), .state(let node), .uri(let node), .touch(let node): node
                }
            }
        }

        let root = AtspiNodeRef(bus: "registry", path: "/root")
        var entries: [AtspiNodeRef: Entry] = [:]
        var calls: [Call] = []
        var hangs = false
        var failsAll = false
        /// The timeouts the calls were given, in the order of the calls (children and state).
        var timeouts: [Int] = []
        /// The ends of the calls that were frozen: running one is the time-out of that call.
        var frozen: [() -> Void] = []
        /// Answers of a hanging backend, kept until the test lets them through.
        var pending: [() -> Void] = []
        /// Children that appear only once the window was touched (the tree is empty at first, as S4 saw it).
        var appearAfterTouch: [AtspiNodeRef: [AtspiNodeRef]] = [:]
        private var counter = 0

        init() {
            entries[root] = Entry(role: "desktop frame")
        }

        @discardableResult
        func add(_ role: String, under parent: AtspiNodeRef, state: UInt64 = 0, uri: String? = nil) -> AtspiNodeRef {
            counter += 1
            // An application has a bus connection of its own; everything below it is on the same one.
            let node = AtspiNodeRef(bus: parent == root ? ":1.\(counter)" : parent.bus, path: "/node/\(counter)")
            entries[node] = Entry(role: role, state: state, uri: uri)
            entries[parent, default: Entry(role: "?")].children.append(node)
            return node
        }

        /// Adds the recorded tree below `parent`; only the document node gets state and URI, which are the harness'.
        @discardableResult
        func add(_ recorded: RecordedNode, under parent: AtspiNodeRef, state: UInt64 = 0, uri: String? = nil) -> AtspiNodeRef {
            let node = add(recorded.role, under: parent, state: state, uri: uri)
            for child in recorded.children ?? [] { add(child, under: node) }
            return node
        }

        /// One application with one window; returns the window.
        func window(active: Bool = true) -> AtspiNodeRef {
            let application = add("application", under: root)
            return add("frame", under: application, state: active ? AtspiState.active : 0)
        }

        private func answer<Value: Sendable>(_ value: Value, _ completion: @escaping (AtspiResult<Value>) -> Void) {
            let run = { [self] in completion(failsAll ? .failure(.unavailable) : .success(value)) }
            if hangs { pending.append(run) } else { run() }
        }

        func children(of node: AtspiNodeRef, timeoutMilliseconds: Int, completion: @escaping (AtspiResult<[AtspiNodeRef]>) -> Void) {
            calls.append(.children(node))
            timeouts.append(timeoutMilliseconds)
            // An app that never answers: its call ends only when the test lets the timeout of the call run out.
            if entries[node]?.isFrozen == true {
                frozen.append { completion(.failure(.unavailable)) }
                return
            }
            guard let entry = entries[node], !entry.isSilent else { return answerFailure(completion) }
            if entry.needsLongTimeout && timeoutMilliseconds < AtspiPageQuery.callMilliseconds {
                return answerFailure(completion)
            }
            answer(entry.children, completion)
        }

        func roleName(of node: AtspiNodeRef, completion: @escaping (AtspiResult<String>) -> Void) {
            calls.append(.role(node))
            guard let entry = entries[node] else { return answerFailure(completion) }
            answer(entry.role, completion)
        }

        func state(of node: AtspiNodeRef, timeoutMilliseconds: Int, completion: @escaping (AtspiResult<UInt64>) -> Void) {
            calls.append(.state(node))
            timeouts.append(timeoutMilliseconds)
            guard let entry = entries[node], !entry.failsState else { return answerFailure(completion) }
            if entry.needsLongTimeout && timeoutMilliseconds < AtspiPageQuery.callMilliseconds {
                return answerFailure(completion)
            }
            answer(entry.state, completion)
        }

        func uri(of node: AtspiNodeRef, completion: @escaping (AtspiResult<String?>) -> Void) {
            calls.append(.uri(node))
            guard let entry = entries[node], !entry.failsURI else { return answerFailure(completion) }
            if entry.isURIPending { return }
            answer(entry.uri, completion)
        }

        func touch(_ node: AtspiNodeRef, completion: @escaping (AtspiResult<Void>) -> Void) {
            calls.append(.touch(node))
            if let later = appearAfterTouch.removeValue(forKey: node) { entries[node]?.children = later }
            answer((), completion)
        }

        private func answerFailure<Value: Sendable>(_ completion: @escaping (AtspiResult<Value>) -> Void) {
            let run = { completion(.failure(.unavailable)) }
            if hangs { pending.append(run) } else { run() }
        }

        /// All calls about `node`.
        func calls(about node: AtspiNodeRef) -> [Call] { calls.filter { $0.node == node } }
        var roleReads: Int { calls.count { if case .role = $0 { true } else { false } } }
    }

    static func recorded(_ name: String) throws -> RecordedNode {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/atspi/\(name).json")
        return try JSONDecoder().decode(RecordedNode.self, from: Data(contentsOf: url))
    }

    /// Runs one query to its end.
    static func run(_ backend: FakeBackend) -> (finished: Bool, page: PageAddress?) {
        var result: (Bool, PageAddress?) = (false, nil)
        let query = AtspiPageQuery(backend: backend)
        query.start { result = (true, $0) }
        return result
    }

    /// Runs one query to its end, with the account of how it ended.
    static func runWithOutcome(_ backend: FakeBackend) -> (page: PageAddress?, outcome: AtspiPageQuery.Outcome?) {
        var page: PageAddress?
        let query = AtspiPageQuery(backend: backend)
        query.start { page = $0 }
        return (page, query.outcome)
    }

    static let shown = AtspiState.showing

    // MARK: The recorded trees

    @Test(arguments: ["brave-simple", "brave-login"])
    func readsHostAndPathOfTheRecordedPage(_ name: String) throws {
        let backend = FakeBackend()
        let window = backend.window()
        // Harness: S4 did not record the value of URI; this is a made-up address of a local test page.
        backend.add(try Self.recorded(name), under: window, state: Self.shown, uri: "http://127.0.0.1:8123/page.html?user=x#top")
        let result = Self.run(backend)
        #expect(result.finished)
        #expect(result.page == PageAddress(host: "127.0.0.1", path: "/page.html"))
    }

    /// A broken app whose tree leads back to the window (and a node to itself) must not loop the read: the window is
    /// placed once, and the page below it is still found.
    @Test func aCycleInTheTreeDoesNotLoopTheRead() {
        let backend = FakeBackend()
        let window = backend.window()
        let panel = backend.add("panel", under: window)
        backend.entries[panel]?.children.append(window)
        backend.entries[panel]?.children.append(panel)
        backend.add("document web", under: panel, state: Self.shown, uri: "http://127.0.0.1:8123/cycle")
        let result = Self.run(backend)
        #expect(result.finished)
        #expect(result.page == PageAddress(host: "127.0.0.1", path: "/cycle"))
    }

    @Test func nothingBelowTheDocumentIsRead() throws {
        let backend = FakeBackend()
        let window = backend.window()
        let document = backend.add(try Self.recorded("brave-login"), under: window, state: Self.shown, uri: "http://127.0.0.1:8123/login")
        let inside = Set(backend.entries[document]?.children ?? [])
        #expect(!inside.isEmpty)
        _ = Self.run(backend)
        // Not even the role of anything in the page, so no password field and no entry is ever touched.
        for call in backend.calls { #expect(!inside.contains(call.node), "\(call) is inside the page") }
        // And of the document itself only the state and the one attribute.
        #expect(backend.calls(about: document) == [.role(document), .state(document), .uri(document)])
    }

    /// The way from the registry to the document and the state bits of every node, as recorded in Brave (one window, one
    /// tab, a local test page). Nothing of it is made up: the bits are the ones the browser reported.
    struct RecordedWindow: Decodable {
        struct Node: Decodable {
            let role: String
            let states: String
            let name: String?
            let uri: String?

            var bits: UInt64 { UInt64(states.dropFirst(2), radix: 16) ?? 0 }
        }

        let application: Node
        let window: Node
        let path: [Node]
        let document: Node
    }

    @Test func theRecordedPathAndStateBitsLeadToThePage() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/atspi/brave-window.json")
        let recorded = try JSONDecoder().decode(RecordedWindow.self, from: Data(contentsOf: url))
        let backend = FakeBackend()
        // Another application in the registry, as there are: nothing active, nothing to read.
        _ = backend.window(active: false)
        let application = backend.add(recorded.application.role, under: backend.root, state: recorded.application.bits)
        var parent = backend.add(recorded.window.role, under: application, state: recorded.window.bits)
        let window = parent
        for node in recorded.path { parent = backend.add(node.role, under: parent, state: node.bits) }
        backend.add(recorded.document.role, under: parent, state: recorded.document.bits, uri: recorded.document.uri)
        // The bits are what `AtspiState` expects: ACTIVE is bit 1 and SHOWING is bit 25.
        #expect(recorded.window.bits & AtspiState.active != 0)
        #expect(recorded.document.bits & AtspiState.showing != 0)
        #expect(Self.run(backend).page == PageAddress(host: "127.0.0.1", path: "/one.html"))
        // The window of the recorded path is the one that was read, and the walk ended at the document.
        #expect(backend.calls.contains(.children(window)))
    }

    @Test func aDocumentWithoutAnAddressGivesNoPage() throws {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add(try Self.recorded("brave-simple"), under: window, state: Self.shown, uri: nil)
        let result = Self.run(backend)
        #expect(result.finished)
        #expect(result.page == nil)
    }

    // MARK: Which nodes are opened

    @Test(arguments: ["password text", "entry", "page tab list", "tool bar", "menu bar"])
    func someNodesAreNeverOpened(_ role: String) {
        let backend = FakeBackend()
        let window = backend.window()
        let closed = backend.add(role, under: window)
        backend.add("document web", under: closed, state: Self.shown, uri: "https://example.com/")
        #expect(Self.run(backend).page == nil)
        #expect(!backend.calls.contains(.children(closed)))
    }

    @Test func aDocumentThatIsNotShownIsSkipped() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, uri: "https://hidden.example.com/")
        backend.add("document web", under: window, state: Self.shown, uri: "https://shown.example.com/a")
        #expect(Self.run(backend).page == PageAddress(host: "shown.example.com", path: "/a"))
    }

    // MARK: More than one document

    /// DevTools, a side panel or a split view show a second document: the page is the one web page among them.
    @Test func aDocumentThatIsNoWebPageIsSkipped() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "devtools://devtools/bundled/inspector.html")
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        backend.add("document web", under: window, state: Self.shown, uri: "chrome-extension://abc/panel.html")
        backend.add("document web", under: window, state: Self.shown, uri: nil)
        #expect(Self.run(backend).page == PageAddress(host: "example.com", path: "/a"))
    }

    @Test func twoWebPagesAreADoubt() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.org/b")
        #expect(Self.run(backend).page == nil)
    }

    @Test func theSameAddressTwiceIsStillTwoDocuments() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        #expect(Self.run(backend).page == nil)
    }

    @Test func theFirstShownWebPageDoesNotHideALaterOne() {
        let backend = FakeBackend()
        let window = backend.window()
        let section = backend.add("section", under: window)
        backend.add("document web", under: section, state: Self.shown, uri: "https://example.com/a")
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.org/b")
        #expect(Self.run(backend).page == nil)
    }

    @Test func aDocumentBelowSeveralLevelsIsFound() {
        let backend = FakeBackend()
        var parent = backend.window()
        for _ in 0..<4 { parent = backend.add("section", under: parent) }
        backend.add("document web", under: parent, state: Self.shown, uri: "https://example.com/deep")
        #expect(Self.run(backend).page == PageAddress(host: "example.com", path: "/deep"))
    }

    // MARK: Which window

    @Test func aWindowThatIsNotActiveIsNotRead() {
        let backend = FakeBackend()
        let window = backend.window(active: false)
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/")
        #expect(Self.run(backend).page == nil)
        #expect(!backend.calls.contains(.children(window)))
    }

    @Test func twoActiveWindowsAreADoubt() {
        let backend = FakeBackend()
        for _ in 0..<2 {
            let window = backend.window()
            backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/")
        }
        #expect(Self.run(backend).page == nil)
    }

    @Test func theActiveWindowOfAnotherAppAmongInactiveOnesIsTheOne() {
        let backend = FakeBackend()
        let other = backend.window(active: false)
        backend.add("document web", under: other, state: Self.shown, uri: "https://other.example.com/")
        let active = backend.window()
        backend.add("document web", under: active, state: Self.shown, uri: "https://active.example.com/x")
        #expect(Self.run(backend).page == PageAddress(host: "active.example.com", path: "/x"))
    }

    // MARK: A hanging app

    /// Every app is asked at the same time, with a short time of its own: an app that never answers costs that time
    /// once, not the whole deadline, and the others are not held up by it.
    @Test func aFrozenAppIsAskedAtTheSameTimeAsTheOthers() {
        let backend = FakeBackend()
        let frozen = backend.add("application", under: backend.root)
        backend.entries[frozen]?.isFrozen = true
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        var result: PageAddress??
        let query = AtspiPageQuery(backend: backend)
        query.start { result = .some($0) }
        // Before the frozen app's time is up, the others have been asked: the windows of the real app were read.
        let reads = backend.calls.filter { if case .children(let node) = $0 { node != frozen } else { false } }
        #expect(reads.count >= 2, "the other apps were asked while the frozen one is still silent")
        #expect(result == nil, "the scan waits for the frozen app's time only")
        #expect(backend.frozen.count == 1)
        backend.frozen.removeFirst()()
        #expect(result == .some(.some(PageAddress(host: "example.com", path: "/a"))))
    }

    @Test func theScanCallsAreShortAndTheTreeCallsAreNot() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        _ = Self.run(backend)
        // The registry, the app and the window state of the scan; the window and the sections of the walk.
        #expect(backend.timeouts.contains(AtspiPageQuery.scanMilliseconds))
        #expect(backend.timeouts.contains(AtspiPageQuery.callMilliseconds))
        #expect(AtspiPageQuery.scanMilliseconds < AtspiPageQuery.callMilliseconds)
        #expect(AtspiPageQuery.scanMilliseconds * 2 < AtspiPageQuery.deadlineMilliseconds)
    }

    @Test func theAppOfTheLastPageIsAskedAloneWhenItsWindowIsActive() {
        let backend = FakeBackend()
        let frozen = backend.add("application", under: backend.root)
        backend.entries[frozen]?.isFrozen = true
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        var result: PageAddress??
        let query = AtspiPageQuery(backend: backend, preferredBus: window.bus)
        query.start { result = .some($0) }
        #expect(result == .some(.some(PageAddress(host: "example.com", path: "/a"))))
        #expect(!backend.calls.contains(.children(frozen)), "the frozen app was never asked")
        #expect(query.successfulBus == window.bus)
    }

    @Test func ifTheAppOfTheLastPageIsNotActiveTheOthersAreAskedToo() {
        let backend = FakeBackend()
        let old = backend.window(active: false)
        let current = backend.window()
        backend.add("document web", under: current, state: Self.shown, uri: "https://example.org/b")
        let query = AtspiPageQuery(backend: backend, preferredBus: old.bus)
        var result: PageAddress?
        query.start { result = $0 }
        #expect(result == PageAddress(host: "example.org", path: "/b"))
        #expect(query.successfulBus == current.bus)
    }

    @Test func noPageLeavesNoSuccessfulApp() {
        let backend = FakeBackend()
        _ = backend.window()
        let query = AtspiPageQuery(backend: backend)
        query.start { _ in }
        #expect(query.successfulBus == nil)
    }

    @Test func anApplicationThatDoesNotAnswerIsSkipped() {
        let backend = FakeBackend()
        let silent = backend.add("application", under: backend.root)
        backend.entries[silent]?.isSilent = true
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/")
        #expect(Self.run(backend).page == PageAddress(host: "example.com", path: "/"))
    }

    // MARK: The tree that is empty at first

    @Test func anEmptyTreeIsReadAgainAfterTheWindowWasTouched() throws {
        let backend = FakeBackend()
        let window = backend.window()
        // Harness: the document appears only after GetRelationSet on the window; S4 saw it once, as a hint. It is
        // made first on a node of its own and then moved below the window by the fake when the window is touched.
        let waiting = backend.add("section", under: backend.add("application", under: backend.root))
        let document = backend.add("document web", under: waiting, state: Self.shown, uri: "https://example.com/a/b?q=1")
        backend.appearAfterTouch[window] = [document]
        #expect(Self.run(backend).page == PageAddress(host: "example.com", path: "/a/b"))
        #expect(backend.calls.filter { $0 == .touch(window) }.count == 1)
    }

    @Test func aTreeThatStaysEmptyIsTouchedOnceAndGivesNoPage() {
        let backend = FakeBackend()
        let window = backend.window()
        let result = Self.run(backend)
        #expect(result.finished)
        #expect(result.page == nil)
        #expect(backend.calls.filter { $0 == .touch(window) }.count == 1)
    }

    @Test func aTreeWithADocumentIsNotTouched() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, uri: "https://example.com/")
        #expect(Self.run(backend).page == nil)
        #expect(!backend.calls.contains(.touch(window)))
    }

    // MARK: Limits

    @Test func theWalkStopsAtTheNodeLimit() {
        let backend = FakeBackend()
        let window = backend.window()
        for _ in 0..<(AtspiPageQuery.maximumNodes * 3) { backend.add("section", under: window) }
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/")
        #expect(Self.run(backend).page == nil)
        #expect(backend.roleReads == AtspiPageQuery.maximumNodes)
    }

    @Test func theNodeLimitIsSharedWithTheSecondRead() {
        let backend = FakeBackend()
        let window = backend.window()
        for _ in 0..<(AtspiPageQuery.maximumNodes - 10) { backend.add("section", under: window) }
        #expect(Self.run(backend).page == nil)
        // The limit minus 10 in the first walk and 10 of the second one, then the limit.
        #expect(backend.roleReads == AtspiPageQuery.maximumNodes)
    }

    /// What the real window looked like: the document comes early, and there are far more nodes after it than the
    /// old limit of 120. The page found must not be thrown away by the walk that goes on.
    @Test func aDocumentFoundEarlyIsKeptWhileManyNodesFollow() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/early")
        for _ in 0..<250 { backend.add("section", under: window) }
        let (page, outcome) = Self.runWithOutcome(backend)
        #expect(page == PageAddress(host: "example.com", path: "/early"))
        #expect(outcome?.reason == "walk-ended")
        #expect(outcome?.nodesRead == 251)
        #expect(outcome?.webPages == 1)
    }

    @Test func atTheNodeLimitTheOnlyPageFoundSoFarIsReported() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/early")
        for _ in 0..<(AtspiPageQuery.maximumNodes * 2) { backend.add("section", under: window) }
        let (page, outcome) = Self.runWithOutcome(backend)
        #expect(page == PageAddress(host: "example.com", path: "/early"))
        #expect(outcome?.reason == "node-limit")
        #expect(backend.roleReads == AtspiPageQuery.maximumNodes)
    }

    @Test func atTheNodeLimitTwoPagesFoundSoFarAreADoubt() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/one")
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/two")
        for _ in 0..<(AtspiPageQuery.maximumNodes * 2) { backend.add("section", under: window) }
        let (page, outcome) = Self.runWithOutcome(backend)
        #expect(page == nil)
        #expect(outcome?.reason == "node-limit")
        #expect(outcome?.webPages == 2)
    }

    @Test func atTheNodeLimitWithoutAPageThereIsNone() {
        let backend = FakeBackend()
        let window = backend.window()
        for _ in 0..<(AtspiPageQuery.maximumNodes * 2) { backend.add("section", under: window) }
        #expect(Self.runWithOutcome(backend).page == nil)
    }

    /// The time is up while a slow part of the tree is still asked: the page found before is reported.
    @Test func whenTheTimeIsUpTheOnlyPageFoundSoFarIsReported() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/found")
        let slow = backend.add("section", under: window)
        backend.entries[slow]?.isFrozen = true
        var result: PageAddress??
        let query = AtspiPageQuery(backend: backend)
        query.start { result = .some($0) }
        #expect(result == nil, "the frozen part still holds the read up")
        query.expire()
        #expect(result == .some(.some(PageAddress(host: "example.com", path: "/found"))))
        #expect(query.outcome?.reason == "deadline")
        #expect(query.successfulBus == window.bus)
    }

    @Test func whenTheTimeIsUpWithTwoPagesOrNoneThereIsNone() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/one")
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/two")
        let slow = backend.add("section", under: window)
        backend.entries[slow]?.isFrozen = true
        var result: PageAddress??
        let query = AtspiPageQuery(backend: backend)
        query.start { result = .some($0) }
        query.expire()
        #expect(result == .some(nil))

        let empty = FakeBackend()
        let emptyWindow = empty.window()
        let hanging = empty.add("section", under: emptyWindow)
        empty.entries[hanging]?.isFrozen = true
        var emptyResult: PageAddress??
        let emptyQuery = AtspiPageQuery(backend: empty)
        emptyQuery.start { emptyResult = .some($0) }
        emptyQuery.expire()
        #expect(emptyResult == .some(nil))
    }

    @Test func theNodesOfALevelAreAskedAtTheSameTimeButNotWithoutLimit() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        for _ in 0..<100 { backend.add("section", under: window) }
        backend.hangs = true
        let query = AtspiPageQuery(backend: backend)
        var result: PageAddress??
        query.start { result = .some($0) }
        var most = 0
        while !backend.pending.isEmpty {
            most = max(most, backend.pending.count)
            let batch = backend.pending
            backend.pending = []
            for answer in batch { answer() }
        }
        #expect(result == .some(.some(PageAddress(host: "example.com", path: "/a"))))
        #expect(most > 1, "the nodes of a level are asked together")
        #expect(most <= AtspiPageQuery.maximumConcurrentCalls)
    }

    @Test func aFinishedReadHasAnOutcomeWithCountsAndNoAddress() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/secret")
        let (_, outcome) = Self.runWithOutcome(backend)
        let text = String(describing: outcome)
        #expect(!text.contains("example"))
        #expect(!text.contains("secret"))
        #expect(outcome?.activeWindows == 1)
        #expect(outcome?.webPages == 1)
    }

    @Test func noActiveWindowAndSeveralAreNamedAsTheReason() {
        let none = FakeBackend()
        _ = none.window(active: false)
        #expect(Self.runWithOutcome(none).outcome?.reason == "no-active-window")
        // Several active windows are all read; without a document in any of them that is the reason.
        let several = FakeBackend()
        _ = several.window()
        _ = several.window()
        let outcome = Self.runWithOutcome(several).outcome
        #expect(outcome?.reason == "no-document")
        #expect(outcome?.activeWindows == 2)
    }

    // MARK: Several active windows

    @Test func theOnlyWebPageOfSeveralActiveWindowsIsThePage() {
        let backend = FakeBackend()
        _ = backend.window()
        let other = backend.window()
        backend.add("document web", under: other, state: Self.shown, uri: "https://example.com/only")
        let (page, outcome) = Self.runWithOutcome(backend)
        #expect(page == PageAddress(host: "example.com", path: "/only"))
        #expect(outcome?.activeWindows == 2)
    }

    @Test func aWindowAndItsMenuThatAreBothActiveGiveThePageOfTheWindow() {
        let backend = FakeBackend()
        let application = backend.add("application", under: backend.root)
        let window = backend.add("frame", under: application, state: AtspiState.active)
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        let menu = backend.add("window", under: application, state: AtspiState.active)
        backend.add("section", under: menu)
        #expect(Self.run(backend).page == PageAddress(host: "example.com", path: "/a"))
    }

    // MARK: The menu of the page (a popup window of its own)

    private struct Popup {
        let backend: FakeBackend
        let application: AtspiNodeRef
        let window: AtspiNodeRef
        let document: AtspiNodeRef
        let previous: AtspiPageSnapshot
    }

    /// A page was read; then its context menu opened: a window of the same app with no document that is the active one,
    /// while the browser window is not any more.
    private func popup(role: String = "window") throws -> Popup {
        let backend = FakeBackend()
        let application = backend.add("application", under: backend.root)
        let window = backend.add("frame", under: application, state: AtspiState.active)
        // A panel between the window and the document, as the recorded tree has several.
        let panel = backend.add("panel", under: window)
        let document = backend.add("document web", under: panel, state: Self.shown, uri: "https://example.com/a")
        let first = AtspiPageQuery(backend: backend)
        first.start { _ in }
        let previous = try #require(first.snapshot)
        backend.entries[window]?.state = 0
        let menu = backend.add(role, under: application, state: AtspiState.active)
        backend.add("section", under: menu)
        return Popup(backend: backend, application: application, window: window, document: document, previous: previous)
    }

    private func read(_ popup: Popup, previous: AtspiPageSnapshot?) -> (page: PageAddress?, query: AtspiPageQuery) {
        let query = AtspiPageQuery(backend: popup.backend, previous: previous)
        var page: PageAddress?
        query.start { page = $0 }
        return (page, query)
    }

    /// The role does not tell a menu from a window: the context menu of Brave is a `frame` like a browser window
    /// (measured). Which windows may keep a page is decided by whether the window in front changed
    /// (`PageWatchState.previousPage`), not here.
    @Test(arguments: ["frame", "window", "menu", "dialog"])
    func anActiveWindowOfTheSameAppWithoutADocumentKeepsThePageShownBehindIt(_ role: String) throws {
        let popup = try popup(role: role)
        let (page, query) = read(popup, previous: popup.previous)
        #expect(page == PageAddress(host: "example.com", path: "/a"))
        #expect(query.outcome?.reason == "path-check")
        #expect(query.snapshot == popup.previous, "kept for the next read, also after the menu")
        #expect(query.successfulBus == popup.window.bus)
        #expect(!query.canBeConfirmed, "a quick check needs the window of the page to be the active one")
    }

    /// The window behind the menu is read in full, so what it really shows counts, not the reference that was kept:
    /// here another tab is in front now, and the old document still says that it is shown, or not.
    @Test(arguments: [true, false])
    func anotherPageShownBehindTheMenuIsThePage(oldStillExists: Bool) throws {
        let popup = try popup(role: "frame")
        if oldStillExists {
            popup.backend.entries[popup.document]?.state = 0
        } else {
            popup.backend.entries[popup.window]?.children = []
        }
        let other = popup.backend.add("document web", under: popup.window, state: Self.shown, uri: "https://other.example.org/b")
        let (page, query) = read(popup, previous: popup.previous)
        #expect(page == PageAddress(host: "other.example.org", path: "/b"))
        #expect(query.snapshot?.window == popup.window)
        #expect(query.snapshot?.document == other)
        #expect(query.snapshot?.address == PageAddress(host: "other.example.org", path: "/b"))
        #expect(!query.canBeConfirmed)
    }

    @Test func twoShownDocumentsBehindTheMenuGiveNoPage() throws {
        let popup = try popup(role: "frame")
        // The way to the old document is broken, so the window is read, and it shows two pages.
        popup.backend.entries[popup.window]?.children = []
        popup.backend.add("document web", under: popup.window, state: Self.shown, uri: "https://example.com/a")
        popup.backend.add("document web", under: popup.window, state: Self.shown, uri: "https://example.com/b")
        let (page, query) = read(popup, previous: popup.previous)
        #expect(page == nil)
        #expect(query.outcome?.reason == "window-below")
    }

    /// A second document beside a way that still holds is not seen by the check. The page it confirms is still shown,
    /// so this can only keep a block, never claim a page that is gone.
    @Test func aSecondDocumentBesideTheWayKeepsThePageThatIsStillShown() throws {
        let popup = try popup(role: "frame")
        popup.backend.add("document web", under: popup.window, state: Self.shown, uri: "https://example.com/b")
        #expect(read(popup, previous: popup.previous).page == PageAddress(host: "example.com", path: "/a"))
    }

    /// The node limit holds for the whole read, the menu and the window below it together.
    @Test func theNodeLimitCountsTheMenuAndTheWindowBelowTogether() throws {
        let popup = try popup(role: "frame")
        // The way is broken, so the window is walked.
        popup.backend.entries[popup.window]?.children = []
        for _ in 0..<AtspiPageQuery.maximumNodes { popup.backend.add("section", under: popup.window) }
        popup.backend.calls = []
        _ = read(popup, previous: popup.previous)
        #expect(popup.backend.roleReads == AtspiPageQuery.maximumNodes)
    }

    /// The context menu and another app that still says its window is active.
    @Test func aMenuBesideAStaleActiveWindowOfAnotherAppKeepsThePage() throws {
        let popup = try popup(role: "frame")
        let other = popup.backend.add("application", under: popup.backend.root)
        let stale = popup.backend.add("frame", under: other, state: AtspiState.active)
        popup.backend.add("section", under: stale)
        let (page, query) = read(popup, previous: popup.previous)
        #expect(page == PageAddress(host: "example.com", path: "/a"))
        #expect(query.successfulBus == popup.window.bus)
    }

    /// A menu with a submenu: two windows of the app without a document are active.
    @Test func aMenuWithASubmenuKeepsThePage() throws {
        let popup = try popup(role: "frame")
        popup.backend.add("frame", under: popup.application, state: AtspiState.active)
        #expect(read(popup, previous: popup.previous).page == PageAddress(host: "example.com", path: "/a"))
    }

    /// No window says that it is active (the menu closed and the window has not taken over yet): the window of the
    /// page is looked at, as under a menu. A real change to another app comes from the daemon.
    @Test func noActiveWindowKeepsThePageReadBefore() throws {
        let popup = try popup(role: "frame")
        for child in popup.backend.entries[popup.application]?.children ?? [] { popup.backend.entries[child]?.state = 0 }
        let (page, query) = read(popup, previous: popup.previous)
        #expect(page == PageAddress(host: "example.com", path: "/a"))
        #expect(query.outcome?.activeWindows == 0)
        #expect(!query.canBeConfirmed)
        #expect(read(popup, previous: nil).page == nil)
    }

    // MARK: The way to the document instead of the whole window

    /// Under a menu the kept page is checked by the way to it: the children of each node on it, the state of the
    /// document and its address. No role is read and nothing is walked.
    @Test func aKeptPageIsCheckedByTheWayToItWithoutAWalk() throws {
        let popup = try popup(role: "frame")
        for _ in 0..<60 { popup.backend.add("section", under: popup.application) }
        popup.backend.calls = []
        let (page, query) = read(popup, previous: popup.previous)
        #expect(page == PageAddress(host: "example.com", path: "/a"))
        #expect(query.outcome?.reason == "path-check")
        #expect(popup.backend.calls.count { if case .touch = $0 { true } else { false } } == 0, "no second walk of the menu")
        let below = popup.backend.calls.filter { $0 == .role(popup.document) }
        #expect(below.isEmpty, "the document is not looked for again")
    }

    /// Brave changes lists beside the way (measured: opening a menu changes the number of nodes): what matters is
    /// that every node on the way still holds the next one.
    @Test func aNodeAddedOrMovedBesideTheWayStillConfirms() throws {
        let popup = try popup(role: "frame")
        popup.backend.add("section", under: popup.window)
        let children = popup.backend.entries[popup.window]?.children ?? []
        popup.backend.entries[popup.window]?.children = children.reversed()
        let (page, query) = read(popup, previous: popup.previous)
        #expect(page == PageAddress(host: "example.com", path: "/a"))
        #expect(query.outcome?.reason == "path-check")
    }

    /// The tab of the page is gone from its place (recorded trees hold only the document of the active tab): the
    /// way is broken, and the window is read in full.
    @Test(arguments: [true, false])
    func aNodeThatLeftTheWayReadsTheWindowInFull(documentItself: Bool) throws {
        let popup = try popup(role: "frame")
        let node = documentItself ? popup.document : popup.previous.path[popup.previous.path.count - 1].node
        for (parent, entry) in popup.backend.entries where entry.children.contains(node) {
            popup.backend.entries[parent]?.children.removeAll { $0 == node }
        }
        if !documentItself {
            popup.backend.add("document web", under: popup.window, state: Self.shown, uri: "https://example.com/a")
        }
        let (_, query) = read(popup, previous: popup.previous)
        #expect(query.outcome?.reason == "window-below")
    }

    /// A second shown document in another active window is a doubt, also one that is no web page: that window may be
    /// the one in front (a new tab page), and the other one only says that it is active.
    @Test(arguments: ["brave://newtab/", "https://example.org/"])
    func anotherActiveWindowWithItsOwnShownDocumentIsADoubt(_ uri: String) {
        let backend = FakeBackend()
        let application = backend.add("application", under: backend.root)
        let first = backend.add("frame", under: application, state: AtspiState.active)
        backend.add("document web", under: first, state: Self.shown, uri: "https://example.com/a")
        let second = backend.add("frame", under: application, state: AtspiState.active)
        backend.add("document web", under: second, state: Self.shown, uri: uri)
        #expect(Self.run(backend).page == nil)
    }

    @Test func devToolsBesideThePageInItsOwnWindowStaysAllowedWithSeveralActiveWindows() {
        let backend = FakeBackend()
        let application = backend.add("application", under: backend.root)
        let window = backend.add("frame", under: application, state: AtspiState.active)
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        backend.add("document web", under: window, state: Self.shown, uri: "devtools://devtools/")
        let menu = backend.add("frame", under: application, state: AtspiState.active)
        backend.add("section", under: menu)
        #expect(Self.run(backend).page == PageAddress(host: "example.com", path: "/a"))
    }

    /// A page found while several windows were active is kept for later reads as well, with the window it is in.
    @Test func aPageFoundAmongSeveralActiveWindowsIsKeptWithItsWindow() throws {
        let backend = FakeBackend()
        _ = backend.window()
        let application = backend.add("application", under: backend.root)
        let window = backend.add("frame", under: application, state: AtspiState.active)
        let panel = backend.add("panel", under: window)
        let document = backend.add("document web", under: panel, state: Self.shown, uri: "https://example.com/a")
        let query = AtspiPageQuery(backend: backend)
        query.start { _ in }
        #expect(query.snapshot == AtspiPageSnapshot(
            window: window, document: document, address: PageAddress(host: "example.com", path: "/a"),
            path: [AtspiPathStep(node: window, children: [panel]), AtspiPathStep(node: panel, children: [document])]
        ))
        #expect(query.successfulBus == window.bus)
    }

    // MARK: A change of the window and a menu, as the agent reads them

    /// What the agent does with a question, an event and the pause timer: each read gets the page the state allows to
    /// keep, and tells the state what it found.
    private final class Watch {
        let backend: FakeBackend
        var state = PageWatchState()
        /// The last page told to the daemon.
        var told: PageAddress??
        /// As the agent keeps them.
        var lastBus: String?
        var lastSnapshot: AtspiPageSnapshot?
        var reads = 0

        init(_ backend: FakeBackend) { self.backend = backend }

        func perform(_ actions: [PageWatchState.Action]) {
            for action in actions {
                switch action {
                case .connect: perform(state.connected(true))
                case .query:
                    let query = AtspiPageQuery(backend: backend, preferredBus: lastBus, previous: state.previousPage)
                    var page: PageAddress?
                    query.start { page = $0 }
                    if page != nil { lastBus = query.successfulBus }
                    lastSnapshot = page == nil ? nil : query.snapshot
                    reads += 1
                    perform(state.finished(page, canConfirm: query.canBeConfirmed, snapshot: query.snapshot))
                case .send(let page):
                    told = .some(page)
                case .verify:
                    guard let kept = state.previousPage else {
                        perform(state.verifyFinished(confirmed: false))
                        continue
                    }
                    var confirmed = false
                    AtspiPageConfirmation(backend: backend, snapshot: kept, kind: .activePath).start { confirmed = $0 }
                    perform(state.verifyFinished(confirmed: confirmed))
                case .quickCheck:
                    var confirmed = false
                    if let lastSnapshot {
                        AtspiPageConfirmation(backend: backend, snapshot: lastSnapshot).start { confirmed = $0 }
                    }
                    perform(state.quickCheckFinished(confirmed: confirmed))
                default: break
                }
            }
        }

        /// A question of the daemon, its answer and the read once more after it.
        func ask(isRecheck: Bool = false) {
            perform(state.watch(true, isRecheck: isRecheck))
            if state.sendNeedsReread { perform(state.rereadOnce()) }
            perform(state.timerFired())
        }

        func event() {
            perform(state.event())
            perform(state.timerFired())
        }

        /// An event that only reports a new title.
        func title() {
            perform(state.nameEvent())
            perform(state.timerFired())
        }
    }

    // MARK: ACTIVE that lags behind a change of the window

    /// Window A with the page `/a` and window B of the same browser with `/b`. The daemon saw the change to B while
    /// the tree still called A active for two reads, so A counts as confirmed; then the tree catches up.
    private func watchAfterALaggingChange() -> (watch: Watch, b: PageAddress) {
        let browser = browser()
        let other = browser.backend.add("frame", under: browser.application)
        browser.backend.add("document web", under: other, state: Self.shown, uri: "https://example.com/b")
        let watch = Watch(browser.backend)
        watch.ask()
        watch.ask()
        #expect(watch.told == .some(blocked))
        browser.backend.entries[browser.window]?.state = 0
        browser.backend.entries[other]?.state = AtspiState.active
        return (watch, PageAddress(host: "example.com", path: "/b"))
    }

    @Test func theEventOfTheWindowThatBecameActiveFindsTheOtherWindow() {
        let (watch, b) = watchAfterALaggingChange()
        watch.event()
        #expect(watch.told == .some(b))
    }

    @Test func aTitleAfterALaggingChangeFindsTheOtherWindow() {
        let (watch, b) = watchAfterALaggingChange()
        watch.title()
        #expect(watch.told == .some(b))
    }

    @Test func aRecheckAfterALaggingChangeFindsTheOtherWindow() {
        let (watch, b) = watchAfterALaggingChange()
        watch.ask(isRecheck: true)
        #expect(watch.told == .some(b))
    }

    /// With the context menu open the check of the active window fails, and the read that follows ends at the way to
    /// the page: no window is walked.
    @Test func underAMenuTheReadAfterAFailedCheckWalksNoWindow() {
        let browser = browser()
        let watch = Watch(browser.backend)
        watch.ask()
        browser.openWindowWithoutDocument()
        watch.event()
        for _ in 0..<50 { browser.backend.add("section", under: browser.application) }
        browser.backend.calls = []
        watch.event()
        #expect(watch.told == .some(blocked))
        #expect(browser.backend.roleReads <= 1, "only the menu is looked into")
        #expect(!browser.backend.calls.contains { if case .touch = $0 { true } else { false } })
    }

    private struct Browser {
        let backend: FakeBackend
        let application: AtspiNodeRef
        let window: AtspiNodeRef

        /// A window of the same app without a document becomes the active one.
        func openWindowWithoutDocument() {
            backend.entries[window]?.state = 0
            let other = backend.add("frame", under: application, state: AtspiState.active)
            backend.add("section", under: other)
        }
    }

    private func browser() -> Browser {
        let backend = FakeBackend()
        let application = backend.add("application", under: backend.root)
        let window = backend.add("frame", under: application, state: AtspiState.active)
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/a")
        return Browser(backend: backend, application: application, window: window)
    }

    private let blocked = PageAddress(host: "example.com", path: "/a")

    @Test func theContextMenuKeepsThePageForEventsAndRechecks() {
        let browser = browser()
        let watch = Watch(browser.backend)
        watch.ask()
        #expect(watch.told == .some(blocked))
        browser.openWindowWithoutDocument()
        watch.event()
        #expect(watch.told == .some(blocked), "the event of the menu that opens")
        watch.ask(isRecheck: true)
        #expect(watch.told == .some(blocked), "the press that was let through")
        watch.event()
        #expect(watch.told == .some(blocked))
    }

    @Test func aChangeOfTheWindowToOneWithoutADocumentIsNotBlocked() {
        let browser = browser()
        let watch = Watch(browser.backend)
        watch.ask()
        browser.openWindowWithoutDocument()
        watch.ask()
        #expect(watch.told == .some(nil))
        watch.event()
        #expect(watch.told == .some(nil))
    }

    /// The daemon asks as soon as the window changed, while the tree may still call the old window active: that first
    /// answer alone must not let the new window keep the page.
    @Test func theOldWindowSeenByTheFirstReadAfterAChangeIsNotKept() {
        let browser = browser()
        let watch = Watch(browser.backend)
        watch.ask()
        watch.perform(watch.state.watch(true))
        #expect(watch.told == .some(blocked), "the tree is behind")
        browser.openWindowWithoutDocument()
        watch.perform(watch.state.rereadOnce())
        watch.perform(watch.state.timerFired())
        #expect(watch.told == .some(nil))
    }

    /// Navigation while a menu is open or after it: the page that is really shown decides.
    @Test func anotherAddressBehindTheMenuIsToldInPlaceOfTheKeptPage() {
        let browser = browser()
        let watch = Watch(browser.backend)
        watch.ask()
        browser.openWindowWithoutDocument()
        for child in browser.backend.entries[browser.window]?.children ?? [] {
            browser.backend.entries[child]?.uri = "https://example.com/other"
        }
        watch.ask(isRecheck: true)
        #expect(watch.told == .some(PageAddress(host: "example.com", path: "/other")))
    }

    @Test func withoutAPageReadBeforeAMenuGivesNoPage() throws {
        let popup = try popup()
        #expect(read(popup, previous: nil).page == nil)
    }

    @Test func aMenuOfAnotherAppDoesNotKeepThePage() throws {
        let popup = try popup()
        let other = popup.backend.add("application", under: popup.backend.root)
        popup.backend.entries[popup.previous.window]?.state = 0
        for child in popup.backend.entries[popup.application]?.children ?? [] { popup.backend.entries[child]?.state = 0 }
        let menu = popup.backend.add("menu", under: other, state: AtspiState.active)
        popup.backend.add("section", under: menu)
        #expect(read(popup, previous: popup.previous).page == nil)
    }

    @Test func aHiddenOrUnreadablePageIsNotKeptAndAnotherAddressIsReadAnew() throws {
        let hidden = try popup()
        hidden.backend.entries[hidden.document]?.state = 0
        #expect(read(hidden, previous: hidden.previous).page == nil)
        let other = try popup()
        other.backend.entries[other.document]?.uri = "https://example.com/b"
        #expect(read(other, previous: other.previous).page == PageAddress(host: "example.com", path: "/b"))
        let failing = try popup()
        failing.backend.entries[failing.document]?.failsURI = true
        #expect(read(failing, previous: failing.previous).page == nil)
        let stateless = try popup()
        stateless.backend.entries[stateless.document]?.failsState = true
        #expect(read(stateless, previous: stateless.previous).page == nil)
    }

    /// A window below the menu that holds no document at all gives no page: nothing is taken on trust.
    @Test func aWindowBelowTheMenuWithoutADocumentGivesNoPage() throws {
        let popup = try popup()
        popup.backend.entries[popup.window]?.children = []
        let (page, query) = read(popup, previous: popup.previous)
        #expect(page == nil)
        #expect(query.outcome?.reason == "window-below")
    }

    @Test func theKeptPageEndsWithTheTimeLimitIfTheDocumentDoesNotAnswer() throws {
        let popup = try popup()
        popup.backend.entries[popup.document]?.isURIPending = true
        var result: PageAddress??
        let query = AtspiPageQuery(backend: popup.backend, previous: popup.previous)
        query.start { result = .some($0) }
        #expect(result == nil)
        query.expire()
        #expect(result == .some(nil))
    }

    // MARK: A browser that is slow at first

    /// The first answers of a browser that has just started can take longer than the short time of the scan. With no
    /// active window found, the apps that did not answer are asked once more with the longer time.
    @Test func anAppThatNeededMoreThanTheScanTimeIsAskedOnceMore() {
        let backend = FakeBackend()
        let application = backend.add("application", under: backend.root)
        backend.entries[application]?.needsLongTimeout = true
        let window = backend.add("frame", under: application, state: AtspiState.active)
        backend.entries[window]?.needsLongTimeout = true
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/slow")
        #expect(Self.run(backend).page == PageAddress(host: "example.com", path: "/slow"))
        #expect(backend.calls.filter { $0 == .children(application) }.count == 2)
    }

    @Test func anAppThatNeverAnswersIsAskedOnlyOnceMore() {
        let backend = FakeBackend()
        let silent = backend.add("application", under: backend.root)
        backend.entries[silent]?.isSilent = true
        let (page, outcome) = Self.runWithOutcome(backend)
        #expect(page == nil)
        #expect(outcome?.reason == "no-active-window")
        #expect(backend.calls.filter { $0 == .children(silent) }.count == 2)
    }

    @Test func noAskingAgainWhenAnActiveWindowWasFound() {
        let backend = FakeBackend()
        let silent = backend.add("application", under: backend.root)
        backend.entries[silent]?.isSilent = true
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/")
        #expect(Self.run(backend).page != nil)
        #expect(backend.calls.filter { $0 == .children(silent) }.count == 1)
    }

    // MARK: A document that could not be read is a doubt

    @Test func aDocumentWhoseStateCannotBeReadMakesThePageADoubt() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/one")
        let other = backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/two")
        backend.entries[other]?.failsState = true
        let (page, outcome) = Self.runWithOutcome(backend)
        #expect(page == nil, "the second document could be a page too")
        #expect(outcome?.reason == "walk-ended")
    }

    @Test func aShownDocumentWhoseAddressCannotBeReadMakesThePageADoubt() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/one")
        let other = backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/two")
        backend.entries[other]?.failsURI = true
        #expect(Self.runWithOutcome(backend).page == nil)
    }

    @Test func aDocumentWithoutAnAddressIsNoDoubt() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/one")
        backend.add("document web", under: window, state: Self.shown, uri: nil)
        #expect(Self.runWithOutcome(backend).page == PageAddress(host: "example.com", path: "/one"))
    }

    @Test func whenTheTimeIsUpBeforeAnotherShownDocumentAnsweredThereIsNoPage() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/one")
        let slow = backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/two")
        backend.entries[slow]?.isURIPending = true
        var result: PageAddress??
        let query = AtspiPageQuery(backend: backend)
        query.start { result = .some($0) }
        query.expire()
        #expect(result == .some(nil))
    }

    /// The node limit without a document that waits for an answer keeps the one page that was found.
    @Test func theNodeLimitWithAllDocumentsAnsweredKeepsTheOnePage() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: Self.shown, uri: "https://example.com/one")
        for _ in 0..<(AtspiPageQuery.maximumNodes * 2) { backend.add("section", under: window) }
        #expect(Self.runWithOutcome(backend).page == PageAddress(host: "example.com", path: "/one"))
    }

    @Test func aDocumentAtTheDepthLimitIsFoundAndOneBelowIsNot() {
        func page(depth: Int) -> PageAddress? {
            let backend = FakeBackend()
            var parent = backend.window()
            for _ in 1..<depth { parent = backend.add("section", under: parent) }
            backend.add("document web", under: parent, state: Self.shown, uri: "https://example.com/")
            return Self.run(backend).page
        }
        #expect(page(depth: AtspiPageQuery.maximumDepth) != nil)
        #expect(page(depth: AtspiPageQuery.maximumDepth + 1) == nil)
    }

    @Test func manyApplicationsAreOnlyLookedAtUpToTheLimit() {
        let backend = FakeBackend()
        for _ in 0..<(AtspiPageQuery.maximumApplications + 20) { _ = backend.window(active: false) }
        #expect(Self.run(backend).page == nil)
        let applications = backend.calls.filter { call in
            if case .children(let node) = call { return node.path.hasPrefix("/node/") } else { return false }
        }
        #expect(applications.count == AtspiPageQuery.maximumApplications)
    }

    // MARK: Failure and a hanging browser

    @Test func aFailingBusGivesNoPage() throws {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add(try Self.recorded("brave-simple"), under: window, state: Self.shown, uri: "https://example.com/")
        backend.failsAll = true
        let result = Self.run(backend)
        #expect(result.finished)
        #expect(result.page == nil)
    }

    @Test func cancelEndsAHangingReadOnceAndLateAnswersChangeNothing() throws {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add(try Self.recorded("brave-simple"), under: window, state: Self.shown, uri: "https://example.com/")
        backend.hangs = true
        var answers: [PageAddress?] = []
        let query = AtspiPageQuery(backend: backend)
        query.start { answers.append($0) }
        #expect(answers.isEmpty)
        query.cancel()
        #expect(answers == [nil])
        let callsBefore = backend.calls.count
        let late = backend.pending
        backend.pending = []
        backend.hangs = false
        for answer in late { answer() }
        query.cancel()
        #expect(answers == [nil])
        #expect(backend.calls.count == callsBefore)
    }

    @Test func nothingIsAskedBeforeStartAndAQueryStartsOnce() {
        let backend = FakeBackend()
        let query = AtspiPageQuery(backend: backend)
        #expect(backend.calls.isEmpty)
        var finished = 0
        query.start { _ in finished += 1 }
        query.start { _ in finished += 1 }
        #expect(finished == 1)
    }

    @Test func theTimeLimitIs300Milliseconds() {
        #expect(AtspiPageQuery.deadlineMilliseconds == 300)
        #expect(PageWatchState.settleMilliseconds < AtspiPageQuery.deadlineMilliseconds)
    }

    // MARK: The address

    @Test(arguments: [
        ("https://example.com/docs/page?q=secret#frag", "example.com", "/docs/page"),
        ("http://Example.COM", "example.com", ""),
        ("https://example.com/", "example.com", "/"),
        ("https://user:pw@example.com:8443/a", "example.com", "/a"),
        ("HTTPS://EXAMPLE.com/Mixed/Case", "example.com", "/Mixed/Case"),
        ("https://example.com?q=1", "example.com", ""),
        ("https://example.com#frag", "example.com", ""),
        ("http://localhost:3000/app#/route?token=abc", "localhost", "/app"),
        ("http://[::1]:3000/a", "::1", "/a"),
        ("https://example.com/a%20b/c", "example.com", "/a%20b/c"),
    ])
    func theAddressKeepsOnlyHostAndPath(uri: String, host: String, path: String) {
        // Harness inputs: made-up addresses.
        #expect(PageAddress(uri: uri) == PageAddress(host: host, path: path))
    }

    @Test(arguments: [
        "", "about:blank", "chrome://settings", "brave://newtab", "file:///etc/passwd", "javascript:alert(1)",
        "view-source:https://example.com", "https://", "https:///path", "https://:80/a", "example.com", "//example.com/a",
        "ftp://example.com/", "https://exa mple.com/", "https://example.com/a b", "data:text/html,hi",
        "https://example.com\\evil.com", "https://[::1/a", "https://exa\tmple.com/", "https://example.com/\u{7F}",
    ])
    func otherAddressesGiveNoPage(_ uri: String) {
        #expect(PageAddress(uri: uri) == nil)
    }

    /// Only the host and the path are checked for spaces, controls and backslashes: what follows `?` or `#` is
    /// dropped and may hold anything.
    @Test(arguments: [
        "https://example.com/a?q=two words", "https://example.com/a?q=a\\b", "https://example.com/a#frag ment",
        "https://example.com?x=a b", "https://example.com/a?q=\u{7F}",
    ])
    func anOddQueryOrFragmentDoesNotSpoilThePage(_ uri: String) {
        let page = PageAddress(uri: uri)
        #expect(page?.host == "example.com")
        #expect(page?.path == (uri.hasPrefix("https://example.com?") ? "" : "/a"))
    }

    @Test func queryAndFragmentNeverReachTheResult() throws {
        let page = try #require(PageAddress(uri: "https://example.com/a?token=SECRET#SECRET2"))
        #expect(page == PageAddress(host: "example.com", path: "/a"))
    }

    @Test func aHugePathIsDroppedButTheHostStays() throws {
        let page = try #require(PageAddress(uri: "https://example.com/" + String(repeating: "a", count: PageAddress.maximumPathBytes)))
        #expect(page == PageAddress(host: "example.com", path: ""))
        let longest = "/" + String(repeating: "a", count: PageAddress.maximumPathBytes - 1)
        #expect(PageAddress(uri: "https://example.com" + longest)?.path == longest)
    }

    @Test func anOverlongHostGivesNoPage() {
        let host = String(repeating: "a", count: PageAddress.maximumHostBytes + 1)
        #expect(PageAddress(uri: "https://\(host)/") == nil)
    }

    // MARK: Source rules

    private static let packageRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private static let pageReadingFiles = [
        "Sources/GestoLinuxKit/AtspiPage.swift",
        "Sources/GestoLinuxKit/AtspiPageConfirmation.swift",
        "Sources/GestoLinuxKit/ChromiumBrowsers.swift",
        "Sources/GestoLinuxKit/PageWatchState.swift",
        "Desktop/Sources/CGestoGtk/gesto_atspi.c",
        "Desktop/Sources/GestoLinuxAgent/AgentPageWatch.swift",
    ]

    /// Normal entries return their content as plain text through the Text interface (S4). No code of the page
    /// reading may use that interface, neither on the bus nor through a library.
    @Test func noSourceOfThePageReadingUsesTheTextInterface() throws {
        for file in Self.pageReadingFiles {
            let text = try String(contentsOf: Self.packageRoot.appendingPathComponent(file), encoding: .utf8)
            let code = text.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
                .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("*") }.joined(separator: "\n")
            for token in ["atspi.Text", "atspi_text", "GetText", "get_text", "GetSelection", "GetCharacterCount",
                          "EditableText", "GetStringAtOffset", "GetTextBeforeOffset", "GetTextAfterOffset"] {
                #expect(!code.contains(token), "\(file) uses \(token)")
            }
        }
        // The interfaces that are used, and no other: Accessible and the Document attribute.
        let source = try String(contentsOf: Self.packageRoot.appendingPathComponent("Desktop/Sources/CGestoGtk/gesto_atspi.c"), encoding: .utf8)
        let interfaces = Set(source.components(separatedBy: "\"").filter { $0.hasPrefix("org.a11y.atspi.") && $0.split(separator: ".").count == 4 })
        #expect(interfaces == ["org.a11y.atspi.Accessible", "org.a11y.atspi.Document", "org.a11y.atspi.Registry"])
        #expect(source.contains("\"URI\""))
    }

    /// The bus can go away while the watch runs. The code in C that cannot be run here is pinned by its source: the
    /// `closed` signal of the connection is connected and taken off before the own close, a connection counts as open
    /// only after the five `RegisterEvent` calls were answered, and the agent turns the loss into `connectionLost`.
    @Test func aLostBusAndFailedRegistrationsAreNoticed() throws {
        let source = try String(contentsOf: Self.packageRoot.appendingPathComponent("Desktop/Sources/CGestoGtk/gesto_atspi.c"), encoding: .utf8)
        #expect(source.contains("g_signal_connect(atspi->connection, \"closed\""))
        let disconnect = try #require(source.range(of: "g_signal_handler_disconnect(atspi->connection"))
        let close = try #require(source.range(of: "g_dbus_connection_close(atspi->connection"))
        #expect(disconnect.lowerBound < close.lowerBound, "the handler goes before the own close")
        #expect(source.contains("atspi_register_ready"), "the answers of RegisterEvent are looked at")
        #expect(source.contains("GESTO_ATSPI_REGISTER_TIMEOUT_MS"))
        let watch = try String(contentsOf: Self.packageRoot.appendingPathComponent("Desktop/Sources/GestoLinuxAgent/AgentPageWatch.swift"), encoding: .utf8)
        #expect(watch.contains("state.connectionLost()"))
    }

    /// A refused RegisterEvent does not end the connection: the page can be read on request, and the next
    /// `page-watch 1` asks for the events again. The C code is pinned by its source.
    @Test func aRefusedRegistrationLeavesTheConnectionOpenAndIsTriedAgain() throws {
        let source = try String(contentsOf: Self.packageRoot.appendingPathComponent("Desktop/Sources/CGestoGtk/gesto_atspi.c"), encoding: .utf8)
        #expect(source.contains("atspi->failed_mask != 0 ? 2 : 1"), "an incomplete set of events still reports a connection")
        #expect(source.contains("void gesto_atspi_register_missing"))
        #expect(!source.contains("registration_failed"))
        let watch = try String(contentsOf: Self.packageRoot.appendingPathComponent("Desktop/Sources/GestoLinuxAgent/AgentPageWatch.swift"), encoding: .utf8)
        #expect(watch.contains("case .registerMissingEvents: bus?.registerMissingEvents()"))
    }

    /// The agent hands the last page to the next read, so a menu of the browser can keep it, and forgets it with the
    /// watch; the daemon names its verdict only with the test switch.
    @Test func theAgentKeepsTheLastPageForTheNextReadAndTheDaemonNamesTheVerdictOnlyWithTheSwitch() throws {
        let watch = try String(contentsOf: Self.packageRoot.appendingPathComponent("Desktop/Sources/GestoLinuxAgent/AgentPageWatch.swift"), encoding: .utf8)
        #expect(watch.contains("let previous = state.previousPage"))
        #expect(watch.contains("previous: previous)"))
        #expect(watch.contains("snapshot: snapshot"))
        #expect(watch.contains("running.canBeConfirmed"))
        #expect(!watch.contains("lastPageSnapshot"), "the state alone decides what may be kept")
        let daemon = try String(contentsOf: Self.packageRoot.appendingPathComponent("Sources/GestoLinuxSystem/DaemonApp.swift"), encoding: .utf8)
        let guarded = try #require(daemon.range(of: "environment[\"GESTO_PAGE_DIAGNOSTICS\"] != nil"))
        let line = try #require(daemon.range(of: "page-diagnostic t=\\(milliseconds) blocked="))
        #expect(guarded.upperBound < line.lowerBound)
        #expect(daemon.components(separatedBy: "page-diagnostic").count == 2, "one line, the verdict only")
    }

    /// Events of other apps are dropped in C, unread, once the browser of the page is known; a "none" that was lost
    /// with the connection is sent again once; events that were refused are asked for again once.
    @Test func theAgentKeepsOnlyTheEventsOfTheBrowserAndOwesNoLostAnswer() throws {
        let source = try String(contentsOf: Self.packageRoot.appendingPathComponent("Desktop/Sources/CGestoGtk/gesto_atspi.c"), encoding: .utf8)
        #expect(source.contains("strcmp(sender, atspi->event_sender)"))
        let watch = try String(contentsOf: Self.packageRoot.appendingPathComponent("Desktop/Sources/GestoLinuxAgent/AgentPageWatch.swift"), encoding: .utf8)
        #expect(watch.contains("self.bus?.setEventSender(lastPageBus)"))
        #expect(watch.contains("if enabled && !isRecheck { bus?.setEventSender(nil) }"), "a new question takes the filter off")
        #expect(watch.contains("owedNoneToken += 1\n                    if isAnswering"), "a report that went in owes no none")
        #expect(watch.contains("kind: .activePath"), "the state never confirms a page by the way alone")
        #expect(watch.contains("if state.sendNeedsReread { perform(state.rereadOnce()) }"))
        #expect(watch.contains("sendNoneAgainOnce()"))
        #expect(watch.contains("retryRegistrationOnce()"))
        #expect(watch.contains("state.timerMilliseconds"))
        #expect(watch.contains("case Int32(GESTO_ATSPI_NAME_EVENT): perform(state.nameEvent())"))
        #expect(source.contains("strcmp(signal, \"PropertyChange\")"), "the name of the signal alone tells a new title")
    }

    /// The fifth event: a window became active (the browser's, after its menu closed). Without a known browser it
    /// must be heard too: a first read that already met the open menu knows no page, and only this event heals it.
    @Test func aWindowThatBecameActiveIsHeardAlsoBeforeTheBrowserIsKnown() throws {
        let source = try String(contentsOf: Self.packageRoot.appendingPathComponent("Desktop/Sources/CGestoGtk/gesto_atspi.c"), encoding: .utf8)
        #expect(source.contains("{\"org.a11y.atspi.Event.Window\", \"Activate\", NULL, \"window:activate\"}"))
        #expect(source.contains("atspi_events[GESTO_ATSPI_EVENTS]"))
        #expect(source.contains("#define GESTO_ATSPI_EVENTS 5"))
        #expect(!source.contains("strcmp(signal, \"Activate\")"), "no rule of its own drops it")
        #expect(!source.contains("index < 4"), "every loop goes over all the events")
    }

    /// The diagnostic line exists for the tests of a whole desktop only: without the switch it writes nothing, and its
    /// parameters cannot carry an address.
    @Test func theDiagnosticLineNeedsTheSwitchAndHasNoRoomForAnAddress() throws {
        let text = try String(
            contentsOf: Self.packageRoot.appendingPathComponent("Desktop/Sources/GestoLinuxAgent/AgentPageDiagnostics.swift"),
            encoding: .utf8
        )
        #expect(text.contains("environment[\"GESTO_PAGE_DIAGNOSTICS\"]"))
        let write = try #require(text.range(of: "private static func write"))
        #expect(text[write.lowerBound...].contains("guard isOn else { return }"))
        #expect(!text.contains("PageAddress"), "no address type is even known to it")
        for token in ["host", "path", "uri", "title"] {
            #expect(!text.lowercased().contains("\(token):"), "no parameter named \(token)")
        }
    }

    /// No address and no host in a log line, an error text or a message to the user.
    @Test func noSourceOfThePageReadingWritesAnythingOut() throws {
        for file in Self.pageReadingFiles {
            let text = try String(contentsOf: Self.packageRoot.appendingPathComponent(file), encoding: .utf8)
            for token in ["g_message", "g_warning", "g_debug", "g_printerr", "g_print(", "g_log", "g_critical", "printf",
                          "print(", "NSLog", "standardError", "gesto_notify", "debugPrint(", "dump("] {
                #expect(!text.contains(token), "\(file) uses \(token)")
            }
        }
    }

    /// Without `page-watch 1` no call, no subscription and no connection to the accessibility bus: only the agent's
    /// page watch opens one, and only from `connect()`, which only `PageWatchState` asks for.
    @Test func theBusIsOpenedOnlyByThePageWatchWhenTheDaemonAsks() throws {
        let desktop = Self.packageRoot.appendingPathComponent("Desktop/Sources")
        let enumerator = try #require(FileManager.default.enumerator(at: desktop, includingPropertiesForKeys: nil))
        var users: [String] = []
        for case let url as URL in enumerator where ["swift", "c", "h"].contains(url.pathExtension) {
            if try String(contentsOf: url, encoding: .utf8).contains("gesto_atspi_open") { users.append(url.lastPathComponent) }
        }
        #expect(users.sorted() == ["AgentPageWatch.swift", "CGestoGtk.h", "gesto_atspi.c"])
        let watch = try String(contentsOf: desktop.appendingPathComponent("GestoLinuxAgent/AgentPageWatch.swift"), encoding: .utf8)
        #expect(watch.components(separatedBy: "AgentAtspiBus(").count == 2, "the bus is created in one place")
        let connect = try #require(watch.range(of: "private func connect()"))
        let created = try #require(watch.range(of: "AgentAtspiBus("))
        let disconnect = try #require(watch.range(of: "private func disconnect()"))
        #expect(connect.lowerBound < created.lowerBound && created.lowerBound < disconnect.lowerBound)
        // The only call of connect() is the `.connect` action of the state machine.
        #expect(watch.components(separatedBy: "case .connect: connect()").count == 2)
    }
}
