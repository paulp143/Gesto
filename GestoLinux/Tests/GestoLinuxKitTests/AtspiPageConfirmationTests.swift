import Testing
@testable import GestoLinuxKit

/// The quick check for events that only report a new title: three calls that can only confirm.
@Suite("Page confirmation")
struct AtspiPageConfirmationTests {
    typealias FakeBackend = AtspiPageTests.FakeBackend

    struct Setup {
        let backend: FakeBackend
        let window: AtspiNodeRef
        let document: AtspiNodeRef
        let snapshot: AtspiPageSnapshot
    }

    /// A window with one shown document and `sections` other nodes, read once in full for the snapshot.
    private func setup(sections: Int = 0) throws -> Setup {
        let backend = FakeBackend()
        let window = backend.window()
        let document = backend.add("document web", under: window, state: AtspiState.showing, uri: "https://example.com/a?q=1")
        for _ in 0..<sections { backend.add("section", under: window) }
        let query = AtspiPageQuery(backend: backend)
        var page: PageAddress?
        query.start { page = $0 }
        #expect(page == PageAddress(host: "example.com", path: "/a"))
        let snapshot = try #require(query.snapshot)
        backend.calls = []
        return Setup(backend: backend, window: window, document: document, snapshot: snapshot)
    }

    private func check(_ setup: Setup) -> Bool? {
        var result: Bool?
        AtspiPageConfirmation(backend: setup.backend, snapshot: setup.snapshot).start { result = $0 }
        return result
    }

    @Test func aFullReadKeepsWhatTheCheckNeeds() throws {
        let setup = try setup()
        #expect(setup.snapshot.window == setup.window)
        #expect(setup.snapshot.document == setup.document)
        #expect(setup.snapshot.address == PageAddress(host: "example.com", path: "/a"))
    }

    @Test func aReadWithoutAPageKeepsNothing() {
        let backend = FakeBackend()
        _ = backend.window()
        let query = AtspiPageQuery(backend: backend)
        query.start { _ in }
        #expect(query.snapshot == nil)
    }

    @Test func aDoubtfulReadKeepsNothing() {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: AtspiState.showing, uri: "https://example.com/a")
        backend.add("document web", under: window, state: AtspiState.showing, uri: "https://example.com/b")
        let query = AtspiPageQuery(backend: backend)
        query.start { _ in }
        #expect(query.snapshot == nil)
    }

    @Test func theCheckConfirmsWithThreeCalls() throws {
        let setup = try setup(sections: 150)
        #expect(check(setup) == true)
        #expect(setup.backend.calls.count == 3)
        #expect(setup.backend.calls.contains(.state(setup.window)))
        #expect(setup.backend.calls.contains(.state(setup.document)))
        #expect(setup.backend.calls.contains(.uri(setup.document)))
    }

    @Test func aFullReadAsksFarMoreThanTheCheck() throws {
        let backend = FakeBackend()
        let window = backend.window()
        backend.add("document web", under: window, state: AtspiState.showing, uri: "https://example.com/a")
        for _ in 0..<150 { backend.add("section", under: window) }
        backend.calls = []
        let query = AtspiPageQuery(backend: backend)
        query.start { _ in }
        #expect(backend.calls.count > 150, "a full read of 150 nodes")
    }

    @Test func aWindowThatIsNotActiveAnyMoreIsNotConfirmed() throws {
        let setup = try setup()
        setup.backend.entries[setup.window]?.state = 0
        #expect(check(setup) == false)
    }

    @Test func aDocumentThatIsNotShownAnyMoreIsNotConfirmed() throws {
        let setup = try setup()
        setup.backend.entries[setup.document]?.state = 0
        #expect(check(setup) == false)
    }

    @Test func anotherAddressIsNotConfirmed() throws {
        let setup = try setup()
        setup.backend.entries[setup.document]?.uri = "https://example.com/b"
        #expect(check(setup) == false)
        setup.backend.entries[setup.document]?.uri = "https://other.example.org/a"
        #expect(check(setup) == false)
        setup.backend.entries[setup.document]?.uri = nil
        #expect(check(setup) == false)
    }

    @Test func theSamePageWithAnotherQueryOrFragmentIsConfirmed() throws {
        let setup = try setup()
        setup.backend.entries[setup.document]?.uri = "https://example.com/a?other=2#top"
        #expect(check(setup) == true)
    }

    @Test func everyFailedCallIsNotConfirmed() throws {
        let window = try setup()
        window.backend.failsAll = true
        #expect(check(window) == false)
        let state = try setup()
        state.backend.entries[state.document]?.failsState = true
        #expect(check(state) == false)
        let address = try setup()
        address.backend.entries[address.document]?.failsURI = true
        #expect(check(address) == false)
    }

    @Test func aCheckThatDoesNotAnswerEndsNotConfirmedWhenTheTimeIsUp() throws {
        let setup = try setup()
        setup.backend.hangs = true
        var result: Bool?
        let confirmation = AtspiPageConfirmation(backend: setup.backend, snapshot: setup.snapshot)
        confirmation.start { result = $0 }
        #expect(result == nil)
        confirmation.expire()
        #expect(result == false)
        // Late answers change nothing.
        setup.backend.hangs = false
        for answer in setup.backend.pending { answer() }
        #expect(result == false)
    }

    @Test func aCancelledCheckSaysNothing() throws {
        let setup = try setup()
        setup.backend.hangs = true
        var told = 0
        let confirmation = AtspiPageConfirmation(backend: setup.backend, snapshot: setup.snapshot)
        confirmation.start { _ in told += 1 }
        confirmation.cancel()
        confirmation.expire()
        for answer in setup.backend.pending { answer() }
        #expect(told == 0)
    }

    /// The check cannot see a second shown document, and a full read can, also after many checks: the checks only
    /// confirm, they never change what the next full read finds.
    @Test func aSecondShownDocumentIsFoundByTheNextFullReadAfterManyChecks() throws {
        let setup = try setup()
        for _ in 0..<50 { #expect(check(setup) == true) }
        let window = setup.window
        setup.backend.add("document web", under: window, state: AtspiState.showing, uri: "https://example.com/devtools-like")
        #expect(check(setup) == true, "the check does not look for it")
        var page: PageAddress?
        var finished = false
        AtspiPageQuery(backend: setup.backend).start { page = $0; finished = true }
        #expect(finished)
        #expect(page == nil, "two pages are a doubt")
    }
}
