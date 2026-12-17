import ApplicationServices
import Foundation
import GestoCore
import Testing

@MainActor
@Suite("BrowserSiteReader")
struct BrowserSiteReaderTests {
    @Test("the supported browsers are exactly Safari, Chrome and Brave")
    func supportedBrowserIdentifiers() {
        #expect(Set(SupportedBrowser.allCases.map(\.rawValue)) == ["com.apple.Safari", "com.google.Chrome", "com.brave.Browser"])
    }

    @Test("only Chromium browsers enable manual accessibility")
    func manualAccessibilityPerBrowser() {
        #expect(SupportedBrowser.safari.enablesManualAccessibility == false)
        #expect(SupportedBrowser.chrome.enablesManualAccessibility == true)
        #expect(SupportedBrowser.brave.enablesManualAccessibility == true)
    }

    @Test(
        "the host of an http(s) URL is taken, nothing else",
        arguments: [
            ("https://www.example.com/a?b#c", "www.example.com"),
            ("http://user:pw@sub.example.com:8080/", "sub.example.com"),
            ("http://[::1]:8080/", "::1"),
            ("HTTPS://Example.COM./p", "Example.COM."),
        ]
    )
    func hostFromHTTPURLs(_ raw: String, _ expected: String) throws {
        let url = try #require(URL(string: raw))
        #expect(SupportedBrowser.pageHost(from: url) == expected)
    }

    @Test(
        "other schemes give no host",
        arguments: ["about:blank", "file:///tmp/a", "chrome://newtab/", "data:text/html,x", "favorites://"]
    )
    func hostFromOtherSchemesIsNil(_ raw: String) throws {
        let url = try #require(URL(string: raw))
        #expect(SupportedBrowser.pageHost(from: url) == nil)
    }

    @Test("a missing host or a non-http scheme with a host gives nil", arguments: ["http:///p", "https://", "ftp://example.com/"])
    func hostWithoutHTTPHostIsNil(_ raw: String) throws {
        let url = try #require(URL(string: raw))
        #expect(SupportedBrowser.pageHost(from: url) == nil)
    }

    @Test(
        "a page host is understood by the site matcher",
        arguments: [
            ("http://[::1]:8080/", "::1"),
            ("HTTPS://Example.COM./p", "example.com"),
            ("https://docs.example.com/a?b#c", "example.com"),
            ("https://user:pw@www.example.com/", "example.com"),
        ]
    )
    func pageHostMatchesDisabledSites(_ raw: String, _ entry: String) throws {
        let url = try #require(URL(string: raw))
        let host = try #require(SupportedBrowser.pageHost(from: url))
        #expect(DisabledSites.contains(host: host, in: [entry]))
    }
}

/// Accessibility stand-in: elements are plain ids, the application element of a pid is the pid.
/// Every read is logged and advances the fake clock by `stepPerCall`.
@MainActor
private final class FakeBrowserAccessibility: BrowserAccessibility {
    typealias Element = Int

    var elements: [Int: [String: Int]] = [:]
    var strings: [Int: [String: String]] = [:]
    var urls: [Int: [String: URL]] = [:]
    var childMap: [Int: [Int]] = [:]
    private(set) var calls: [String] = []
    private(set) var manualAccessibilityCalls: [Int] = []
    var onEnableManualAccessibility: (() -> Void)?
    var manualAccessibilityResult: AXError = .success
    var elapsed: Duration = .zero
    var stepPerCall: Duration = .zero

    private func record(_ call: String) {
        calls.append(call)
        elapsed += stepPerCall
    }

    func applicationElement(pid: pid_t) -> Int {
        Int(pid)
    }

    func element(_ attribute: String, of element: Int) -> Int? {
        record("\(attribute)@\(element)")
        return elements[element]?[attribute]
    }

    func string(_ attribute: String, of element: Int) -> String? {
        record("\(attribute)@\(element)")
        return strings[element]?[attribute]
    }

    func url(_ attribute: String, of element: Int) -> URL? {
        record("\(attribute)@\(element)")
        return urls[element]?[attribute]
    }

    func children(of element: Int, limit: Int) -> [Int] {
        record("children@\(element)")
        return Array((childMap[element] ?? []).prefix(limit))
    }

    func enableManualAccessibility(on application: Int) -> AXError {
        manualAccessibilityCalls.append(application)
        onEnableManualAccessibility?()
        return manualAccessibilityResult
    }
}

/// Mutable frontmost pid for tests that switch the app.
@MainActor
private final class PIDBox {
    var pid: pid_t

    init(_ pid: pid_t) {
        self.pid = pid
    }
}

@MainActor
private func makeReader(
    _ fake: FakeBrowserAccessibility,
    front: @escaping @MainActor () -> (bundleIdentifier: String, pid: pid_t)? = { (bundleIdentifier: "com.apple.Safari", pid: 10) },
    manual: @escaping @MainActor (SupportedBrowser) -> Bool = { $0.enablesManualAccessibility }
) -> BrowserSiteReader<FakeBrowserAccessibility> {
    let start = ContinuousClock.now
    return BrowserSiteReader(
        accessibility: fake,
        frontmostApplication: front,
        enablesManualAccessibility: manual,
        now: { start + fake.elapsed }
    )
}

/// Window 100 (focused, of app 10) → group 101 → scroll area 102 → web area 103.
@MainActor
private func addWebTree(_ fake: FakeBrowserAccessibility, windowDocument: URL? = nil, webAreaURL: URL? = nil) {
    fake.elements[10] = ["AXFocusedWindow": 100]
    fake.childMap[100] = [101]
    fake.childMap[101] = [102]
    fake.childMap[102] = [103]
    fake.strings[101] = ["AXRole": "AXGroup"]
    fake.strings[102] = ["AXRole": "AXScrollArea"]
    fake.strings[103] = ["AXRole": "AXWebArea"]
    if let windowDocument { fake.urls[100] = ["AXDocument": windowDocument] }
    if let webAreaURL { fake.urls[103] = ["AXURL": webAreaURL] }
}

@MainActor
@Suite("BrowserSiteReader current host")
struct BrowserSiteReaderCurrentHostTests {
    @Test("a non-browser frontmost app gives nil without any Accessibility call")
    func nonBrowserGivesNilWithoutAccessibilityCall() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "https://www.example.com/")!)
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.apple.finder", pid: 10) })
        #expect(reader.currentHost() == nil)
        #expect(fake.calls.isEmpty)
    }

    @Test("no frontmost app gives nil without any Accessibility call")
    func noFrontmostAppGivesNil() {
        let fake = FakeBrowserAccessibility()
        let reader = makeReader(fake, front: { () -> (bundleIdentifier: String, pid: pid_t)? in nil })
        #expect(reader.currentHost() == nil)
        #expect(fake.calls.isEmpty)
    }

    @Test("the focused window's document gives the host without searching")
    func cheapPathReadsWindowDocument() throws {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "https://www.example.com/x?y")!)
        let reader = makeReader(fake)
        #expect(reader.currentHost() == "www.example.com")
        #expect(!fake.calls.contains { $0.hasPrefix("AXRole@") || $0.hasPrefix("children@") })
    }

    @Test("the web area URL is found when the window has no document")
    func fallbackFindsWebAreaURL() throws {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, webAreaURL: URL(string: "https://docs.example.com/p")!)
        let reader = makeReader(fake)
        #expect(reader.currentHost() == "docs.example.com")
    }

    @Test("the children of a web area are never read")
    func webAreaChildrenAreNeverRead() throws {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, webAreaURL: URL(string: "about:blank")!)
        fake.childMap[103] = [104]
        fake.strings[104] = ["AXRole": "AXStaticText"]
        _ = makeReader(fake).currentHost()
        #expect(!fake.calls.contains("children@103"))
        #expect(!fake.calls.contains("AXRole@104"))
    }

    @Test("a missing focused window gives nil")
    func missingFocusedWindowGivesNil() {
        let fake = FakeBrowserAccessibility()
        #expect(makeReader(fake).currentHost() == nil)
    }

    @Test("a web area without an http(s) URL gives nil")
    func nonHTTPWebAreaGivesNil() throws {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, webAreaURL: URL(string: "about:blank")!)
        #expect(makeReader(fake).currentHost() == nil)
    }

    /// Window 100 with children 1...32 (visits 2...33). Only nodes 1, 2 and 3 have children, 32 each,
    /// so node 3's child at index `i` is visit number 98 + i. Child `webAreaIndex` of node 3 is a web area.
    private func addNodeLimitTree(_ fake: FakeBrowserAccessibility, webAreaIndex: Int) {
        fake.elements[10] = ["AXFocusedWindow": 100]
        fake.childMap[100] = Array(1...32)
        for node in 1...3 {
            fake.childMap[node] = (0..<32).map { 1000 + node * 100 + $0 }
        }
        fake.childMap[3]?[webAreaIndex] = 9999
        fake.strings[9999] = ["AXRole": "AXWebArea"]
        fake.urls[9999] = ["AXURL": URL(string: "https://example.com/")!]
    }

    @Test("the web area that is visit number 120 is still found")
    func nodeLimitAllowsTheHundredAndTwentiethVisit() {
        let fake = FakeBrowserAccessibility()
        addNodeLimitTree(fake, webAreaIndex: 22)
        #expect(makeReader(fake).currentHost() == "example.com")
    }

    @Test("the web area that is visit number 121 is not visited, and exactly 120 nodes are")
    func nodeLimitStopsAfterHundredAndTwentyVisits() {
        let fake = FakeBrowserAccessibility()
        addNodeLimitTree(fake, webAreaIndex: 23)
        #expect(makeReader(fake).currentHost() == nil)
        #expect(fake.calls.filter { $0.hasPrefix("AXRole@") }.count == 120)
    }

    @Test("at most 32 children of a node are taken")
    func childLimitIsThirtyTwo() {
        for (index, expected) in [(31, "example.com"), (32, nil)] as [(Int, String?)] {
            let fake = FakeBrowserAccessibility()
            fake.elements[10] = ["AXFocusedWindow": 100]
            var children = Array(1...40)
            children[index] = 9999
            fake.childMap[100] = children
            fake.strings[9999] = ["AXRole": "AXWebArea"]
            fake.urls[9999] = ["AXURL": URL(string: "https://example.com/")!]
            #expect(makeReader(fake).currentHost() == expected, "web area at child \(index)")
        }
    }

    @Test("a cycle in the tree ends at the depth limit: the window plus ten more visits")
    func cycleEndsAtTheDepthLimit() {
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        fake.childMap[100] = [100]
        #expect(makeReader(fake).currentHost() == nil)
        #expect(fake.calls.filter { $0.hasPrefix("AXRole@") }.count == 11)
    }

    @Test("the search is breadth-first: a shallow web area wins over a deeper one listed earlier")
    func searchIsBreadthFirst() {
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        fake.childMap[100] = [1, 2]
        fake.childMap[1] = [3]
        fake.strings[2] = ["AXRole": "AXWebArea"]
        fake.urls[2] = ["AXURL": URL(string: "https://shallow.com/")!]
        fake.strings[3] = ["AXRole": "AXWebArea"]
        fake.urls[3] = ["AXURL": URL(string: "https://deep.com/")!]
        #expect(makeReader(fake).currentHost() == "shallow.com")
    }

    @Test("a web area without an http(s) URL does not hide the next one")
    func siblingAfterNonHTTPWebAreaIsFound() {
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        fake.childMap[100] = [1, 2, 3]
        for id in 1...3 { fake.strings[id] = ["AXRole": "AXWebArea"] }
        fake.urls[1] = ["AXURL": URL(string: "about:blank")!]
        fake.urls[3] = ["AXURL": URL(string: "https://example.com/")!]
        #expect(makeReader(fake).currentHost() == "example.com")
    }

    @Test("a window document without a host falls back to the web area")
    func nonHTTPWindowDocumentFallsBack() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "about:blank")!, webAreaURL: URL(string: "https://example.com/")!)
        #expect(makeReader(fake).currentHost() == "example.com")
    }

    @Test("a web area at depth 11 is beyond the search depth")
    func searchRespectsDepthLimit() {
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        for depth in 0..<11 { fake.childMap[100 + depth] = [101 + depth] }
        fake.strings[111] = ["AXRole": "AXWebArea"]
        fake.urls[111] = ["AXURL": URL(string: "https://example.com/")!]
        #expect(makeReader(fake).currentHost() == nil)
    }

    @Test("a web area at depth 10 is still found")
    func webAreaAtMaximumDepthIsFound() throws {
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        for depth in 0..<10 { fake.childMap[100 + depth] = [101 + depth] }
        fake.strings[110] = ["AXRole": "AXWebArea"]
        fake.urls[110] = ["AXURL": URL(string: "https://example.com/")!]
        #expect(makeReader(fake).currentHost() == "example.com")
    }

    /// Window 100 is a web area with a good URL, so only the deadline guards decide how far the read gets.
    private func addWindowWebArea(_ fake: FakeBrowserAccessibility, role: String) {
        fake.elements[10] = ["AXFocusedWindow": 100]
        fake.strings[100] = ["AXRole": role]
        fake.urls[100] = ["AXURL": URL(string: "https://example.com/")!]
        fake.childMap[100] = [101]
    }

    @Test("the window document is not read once the budget is spent after the window")
    func budgetGuardsTheDocumentRead() {
        let fake = FakeBrowserAccessibility()
        addWindowWebArea(fake, role: "AXWebArea")
        fake.stepPerCall = .milliseconds(50)
        #expect(makeReader(fake).currentHost() == nil)
        #expect(fake.calls == ["AXFocusedWindow@10"])
    }

    @Test("a web area's URL is not read once the budget is spent after its role")
    func budgetGuardsTheWebAreaURLRead() {
        let fake = FakeBrowserAccessibility()
        addWindowWebArea(fake, role: "AXWebArea")
        fake.stepPerCall = .milliseconds(15)
        #expect(makeReader(fake).currentHost() == nil)
        #expect(fake.calls == ["AXFocusedWindow@10", "AXDocument@100", "AXRole@100"])
    }

    @Test("children are not read once the budget is spent after the role")
    func budgetGuardsTheChildrenRead() {
        let fake = FakeBrowserAccessibility()
        addWindowWebArea(fake, role: "AXGroup")
        fake.stepPerCall = .milliseconds(15)
        #expect(makeReader(fake).currentHost() == nil)
        #expect(fake.calls == ["AXFocusedWindow@10", "AXDocument@100", "AXRole@100"])
    }

    @Test("the budget is 40 ms and one messaging timeout is 20 ms")
    func budgetConstants() {
        #expect(BrowserSiteReader<FakeBrowserAccessibility>.budget == .milliseconds(40))
        #expect(MacBrowserAccessibility.messagingTimeout == 0.02)
    }

    @Test("a spent budget skips manual accessibility and the retry, and the pid is not marked")
    func spentBudgetSkipsManualAccessibility() {
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        fake.stepPerCall = .milliseconds(60)
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) })
        #expect(reader.currentHost() == nil)
        #expect(fake.manualAccessibilityCalls.isEmpty)
        #expect(fake.calls.filter { $0 == "AXFocusedWindow@10" }.count == 1)
        #expect(reader.manualAccessibilityPIDs.isEmpty)
    }

    @Test("after a spent budget the pid is not read again until the backoff has passed")
    func unresponsiveBrowserIsNotReadAgainUntilBackoffPassed() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "https://example.com/")!)
        fake.stepPerCall = .milliseconds(60)
        let reader = makeReader(fake)
        #expect(reader.currentHost() == nil)
        let callsAfterFirstRead = fake.calls.count

        #expect(reader.currentHost() == nil)
        #expect(fake.calls.count == callsAfterFirstRead)

        fake.stepPerCall = .zero
        fake.elapsed += .seconds(2)
        #expect(reader.currentHost() == "example.com")
    }

    @Test("the backoff applies only to the unresponsive pid")
    func backoffIsPerPID() {
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        fake.stepPerCall = .milliseconds(60)
        let box = PIDBox(10)
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.apple.Safari", pid: box.pid) })
        #expect(reader.currentHost() == nil)

        fake.stepPerCall = .zero
        fake.urls[200] = ["AXDocument": URL(string: "https://other.com/")!]
        fake.elements[11] = ["AXFocusedWindow": 200]
        box.pid = 11
        #expect(reader.currentHost() == "other.com")
    }

    @Test("Chrome gets manual accessibility once per pid, and only after a failed read")
    func chromeSetsManualAccessibilityOncePerPIDOnlyAfterFailedRead() {
        let fake = FakeBrowserAccessibility()
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) })
        #expect(reader.currentHost() == nil)
        #expect(fake.manualAccessibilityCalls == [10])
        #expect(fake.calls.filter { $0 == "AXFocusedWindow@10" }.count == 2)

        #expect(reader.currentHost() == nil)
        #expect(fake.manualAccessibilityCalls == [10])
    }

    @Test("the retry after manual accessibility can succeed")
    func manualAccessibilityRetryCanSucceed() throws {
        let fake = FakeBrowserAccessibility()
        let url = URL(string: "https://example.com/")!
        fake.onEnableManualAccessibility = { addWebTree(fake, webAreaURL: url) }
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) })
        #expect(reader.currentHost() == "example.com")
    }

    /// The gate path runs on every trigger press: a browser that rejects the attribute is still marked (#307).
    @Test func rejectedManualAccessibilityIsStillMarkedOnTheGatePath() {
        let fake = FakeBrowserAccessibility()
        fake.manualAccessibilityResult = .attributeUnsupported
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.brave.Browser", pid: 10) })
        #expect(reader.currentHost() == nil)
        #expect(reader.currentHost() == nil)
        #expect(fake.manualAccessibilityCalls == [10])
        #expect(reader.manualAccessibilityPIDs == [10])
    }

    @Test("a readable Chrome window never gets manual accessibility")
    func noManualAccessibilityWhenReadSucceeds() throws {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "https://example.com/")!)
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) })
        #expect(reader.currentHost() == "example.com")
        #expect(fake.manualAccessibilityCalls.isEmpty)
    }

    @Test("Safari never gets manual accessibility")
    func safariNeverSetsManualAccessibility() {
        let fake = FakeBrowserAccessibility()
        #expect(makeReader(fake).currentHost() == nil)
        #expect(fake.manualAccessibilityCalls.isEmpty)
    }

    @Test("Brave gets manual accessibility")
    func braveSetsManualAccessibility() {
        let fake = FakeBrowserAccessibility()
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.brave.Browser", pid: 10) })
        #expect(reader.currentHost() == nil)
        #expect(fake.manualAccessibilityCalls == [10])
    }

    @Test("manual accessibility can be switched off per browser")
    func manualAccessibilityCanBeSwitchedOff() {
        let fake = FakeBrowserAccessibility()
        let reader = makeReader(
            fake,
            front: { (bundleIdentifier: "com.google.Chrome", pid: 10) },
            manual: { _ in false }
        )
        #expect(reader.currentHost() == nil)
        #expect(fake.manualAccessibilityCalls.isEmpty)
    }

    @Test("a new pid gets manual accessibility again")
    func newPIDGetsManualAccessibilityAgain() {
        let fake = FakeBrowserAccessibility()
        let box = PIDBox(10)
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: box.pid) })
        _ = reader.currentHost()
        box.pid = 11
        _ = reader.currentHost()
        #expect(fake.manualAccessibilityCalls == [10, 11])
    }

    @Test("remembered pids are bounded: the set is cleared when it is full, and old pids are re-enabled")
    func rememberedPIDsAreBounded() {
        let fake = FakeBrowserAccessibility()
        let box = PIDBox(1)
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: box.pid) })
        for pid in 1...32 {
            box.pid = pid_t(pid)
            _ = reader.currentHost()
        }
        #expect(reader.manualAccessibilityPIDs.count == 32)

        box.pid = 33
        _ = reader.currentHost()
        #expect(reader.manualAccessibilityPIDs == [33])
        #expect(fake.manualAccessibilityCalls.count == 33)

        box.pid = 1
        _ = reader.currentHost()
        #expect(fake.manualAccessibilityCalls.count == 34)

        box.pid = 33
        _ = reader.currentHost()
        #expect(fake.manualAccessibilityCalls.count == 34)
    }

    @Test("an invalid pid gives nil without any Accessibility call", arguments: [pid_t(0), pid_t(-1)])
    func invalidPIDGivesNil(_ pid: pid_t) {
        let fake = FakeBrowserAccessibility()
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.apple.Safari", pid: pid) })
        #expect(reader.currentHost() == nil)
        #expect(fake.calls.isEmpty)
    }

    @Test(
        "browser look-alikes are no supported browsers",
        arguments: ["com.google.Chrome.canary", "com.apple.SafariTechnologyPreview", "com.brave.Browser.beta"]
    )
    func lookAlikeBundleIdentifiersAreIgnored(_ identifier: String) {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "https://example.com/")!)
        let reader = makeReader(fake, front: { (bundleIdentifier: identifier, pid: 10) })
        #expect(reader.currentHost() == nil)
        #expect(fake.calls.isEmpty)
    }

    @Test("the manual accessibility switch can also turn it on for Safari")
    func manualAccessibilitySwitchCanTurnItOn() {
        let fake = FakeBrowserAccessibility()
        let reader = makeReader(fake, manual: { _ in true })
        #expect(reader.currentHost() == nil)
        #expect(fake.manualAccessibilityCalls == [10])
    }

    #if DEBUG
    @Test("the debug switch turns AXManualAccessibility off for Chrome")
    func debugSwitchOffSkipsManualAccessibility() {
        let diagnostics = SiteDetectionDiagnostics()
        diagnostics.isManualAccessibilityEnabled = false
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        let reader = makeReader(
            fake,
            front: { (bundleIdentifier: "com.google.Chrome", pid: 10) },
            manual: { diagnostics.allowsManualAccessibility(for: $0) }
        )
        #expect(reader.currentHost() == nil)
        #expect(fake.manualAccessibilityCalls.isEmpty)
        #expect(reader.manualAccessibilityPIDs.isEmpty)
    }

    @Test("the debug switch on sets AXManualAccessibility for Chrome")
    func debugSwitchOnSetsManualAccessibility() {
        let diagnostics = SiteDetectionDiagnostics()
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        let reader = makeReader(
            fake,
            front: { (bundleIdentifier: "com.google.Chrome", pid: 10) },
            manual: { diagnostics.allowsManualAccessibility(for: $0) }
        )
        #expect(reader.currentHost() == nil)
        #expect(fake.manualAccessibilityCalls == [10])
    }
    #endif
}

@Suite("BrowserSiteReader page")
struct BrowserSitePageTests {
    @Test(
        "the page of an http(s) URL is its host and its percent-encoded path, nothing else",
        arguments: [
            ("https://www.example.com/a/b?c#d", "www.example.com", "/a/b"),
            ("https://x.com", "x.com", ""),
            ("https://x.com/", "x.com", "/"),
            ("http://x.com/M%c3%bc", "x.com", "/M%c3%bc"),
            ("http://user:pw@sub.example.com:8080/p/q", "sub.example.com", "/p/q"),
            ("https://example.com/a%2Fb", "example.com", "/a%2Fb"),
        ]
    )
    func pageFromHTTPURLs(_ raw: String, _ host: String, _ path: String) throws {
        let url = try #require(URL(string: raw))
        #expect(SupportedBrowser.page(from: url) == ActivePage(host: host, path: path))
    }

    @Test(
        "other schemes and a missing host give no page",
        arguments: ["about:blank", "file:///tmp/a", "chrome://newtab/", "ftp://example.com/p", "http:///p", "https://"]
    )
    func noPageForOtherURLs(_ raw: String) throws {
        let url = try #require(URL(string: raw))
        #expect(SupportedBrowser.page(from: url) == nil)
    }

    @Test("a page from the reader matches a blocked link")
    func pageMatchesBlockedLink() throws {
        let url = try #require(URL(string: "https://www.youtube.com/watch?v=abc"))
        let page = try #require(SupportedBrowser.page(from: url))
        let links = BlockedLinks([try #require(BlockedSite(host: "youtube.com", path: "/watch"))])
        #expect(!ActiveSiteGate.gesturesAllowed(page: page, disabledSites: [], disabledLinks: links))
    }
}

@MainActor
@Suite("BrowserSiteReader current page")
struct BrowserSiteReaderCurrentPageTests {
    @Test("a non-browser frontmost app gives nil without any Accessibility call")
    func nonBrowserGivesNil() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "https://www.example.com/a")!)
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.apple.finder", pid: 10) })
        #expect(reader.currentPage() == nil)
        #expect(fake.calls.isEmpty)
    }

    @Test("the focused window's document gives host and path without searching")
    func cheapPath() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "https://www.example.com/x/y?z")!)
        #expect(makeReader(fake).currentPage() == ActivePage(host: "www.example.com", path: "/x/y"))
        #expect(!fake.calls.contains { $0.hasPrefix("AXRole@") || $0.hasPrefix("children@") })
    }

    @Test("the web area URL is used when the window has no document")
    func webAreaFallback() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, webAreaURL: URL(string: "https://docs.example.com/p/q")!)
        #expect(makeReader(fake).currentPage() == ActivePage(host: "docs.example.com", path: "/p/q"))
    }

    @Test("a window document without a host falls back to the web area")
    func nonHTTPDocumentFallsBack() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "about:blank")!, webAreaURL: URL(string: "https://a.com/z")!)
        #expect(makeReader(fake).currentPage() == ActivePage(host: "a.com", path: "/z"))
    }

    @Test("a web area without an http(s) URL gives nil")
    func nonHTTPWebArea() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, webAreaURL: URL(string: "about:blank")!)
        #expect(makeReader(fake).currentPage() == nil)
    }

    @Test("the children of a web area are never read")
    func webAreaChildrenAreNeverRead() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, webAreaURL: URL(string: "https://a.com/p")!)
        fake.childMap[103] = [104]
        fake.strings[104] = ["AXRole": "AXStaticText"]
        _ = makeReader(fake).currentPage()
        #expect(!fake.calls.contains("children@103"))
        #expect(!fake.calls.contains("AXRole@104"))
    }

    @Test("it makes exactly the same Accessibility calls as currentHost")
    func sameCallsAsCurrentHost() {
        let url = URL(string: "https://docs.example.com/p/q")!
        let hostFake = FakeBrowserAccessibility()
        addWebTree(hostFake, webAreaURL: url)
        let pageFake = FakeBrowserAccessibility()
        addWebTree(pageFake, webAreaURL: url)
        #expect(makeReader(hostFake).currentHost() == "docs.example.com")
        #expect(makeReader(pageFake).currentPage()?.host == "docs.example.com")
        #expect(pageFake.calls == hostFake.calls)
        #expect(!pageFake.calls.isEmpty)
    }

    @Test("the window document is not read once the budget is spent after the window")
    func budgetGuardsTheDocumentRead() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "https://example.com/a")!)
        fake.stepPerCall = .milliseconds(50)
        #expect(makeReader(fake).currentPage() == nil)
        #expect(fake.calls == ["AXFocusedWindow@10"])
    }

    @Test("after a spent budget the pid is not read again until the backoff has passed")
    func backoffAppliesToPages() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "https://example.com/a/b")!)
        fake.stepPerCall = .milliseconds(60)
        let reader = makeReader(fake)
        #expect(reader.currentPage() == nil)
        let callsAfterFirstRead = fake.calls.count

        #expect(reader.currentPage() == nil)
        #expect(fake.calls.count == callsAfterFirstRead)

        fake.stepPerCall = .zero
        fake.elapsed += .seconds(2)
        #expect(reader.currentPage() == ActivePage(host: "example.com", path: "/a/b"))
    }

    @Test("a host read and a page read share the backoff")
    func backoffIsShared() {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: URL(string: "https://example.com/a")!)
        fake.stepPerCall = .milliseconds(60)
        let reader = makeReader(fake)
        #expect(reader.currentHost() == nil)
        let callsAfterFirstRead = fake.calls.count
        #expect(reader.currentPage() == nil)
        #expect(fake.calls.count == callsAfterFirstRead)
    }

    @Test("Chrome gets manual accessibility once per pid when the page read fails")
    func chromeManualAccessibility() {
        let fake = FakeBrowserAccessibility()
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) })
        #expect(reader.currentPage() == nil)
        #expect(fake.manualAccessibilityCalls == [10])
        #expect(reader.currentPage() == nil)
        #expect(fake.manualAccessibilityCalls == [10])
    }

    @Test("the retry after manual accessibility can return a page")
    func manualAccessibilityRetry() {
        let fake = FakeBrowserAccessibility()
        let url = URL(string: "https://example.com/deep/link")!
        fake.onEnableManualAccessibility = { addWebTree(fake, webAreaURL: url) }
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) })
        #expect(reader.currentPage() == ActivePage(host: "example.com", path: "/deep/link"))
    }
}
