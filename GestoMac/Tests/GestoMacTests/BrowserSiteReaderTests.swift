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

    func enableManualAccessibility(on application: Int) {
        manualAccessibilityCalls.append(application)
        onEnableManualAccessibility?()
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
        addWebTree(fake, windowDocument: try #require(URL(string: "https://www.example.com/x?y")))
        let reader = makeReader(fake)
        #expect(reader.currentHost() == "www.example.com")
        #expect(!fake.calls.contains { $0.hasPrefix("AXRole@") || $0.hasPrefix("children@") })
    }

    @Test("the web area URL is found when the window has no document")
    func fallbackFindsWebAreaURL() throws {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, webAreaURL: try #require(URL(string: "https://docs.example.com/p")))
        let reader = makeReader(fake)
        #expect(reader.currentHost() == "docs.example.com")
    }

    @Test("the children of a web area are never read")
    func webAreaChildrenAreNeverRead() throws {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, webAreaURL: try #require(URL(string: "about:blank")))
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
        addWebTree(fake, webAreaURL: try #require(URL(string: "about:blank")))
        #expect(makeReader(fake).currentHost() == nil)
    }

    @Test("the search visits at most 120 nodes")
    func searchRespectsNodeLimit() {
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        fake.childMap[100] = Array(1...32)
        for parent in 1...32 {
            fake.childMap[parent] = (0..<32).map { 1000 + parent * 32 + $0 }
        }
        // Only reachable after more than 120 visited nodes.
        fake.childMap[32] = [9999]
        fake.strings[9999] = ["AXRole": "AXWebArea"]
        fake.urls[9999] = ["AXURL": URL(string: "https://example.com/")!]

        #expect(makeReader(fake).currentHost() == nil)
        #expect(fake.calls.filter { $0.hasPrefix("AXRole@") }.count <= 120)
    }

    @Test("a web area at depth 12 is beyond the search depth")
    func searchRespectsDepthLimit() throws {
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        for depth in 0..<12 { fake.childMap[100 + depth] = [101 + depth] }
        fake.strings[112] = ["AXRole": "AXWebArea"]
        fake.urls[112] = ["AXURL": try #require(URL(string: "https://example.com/"))]
        #expect(makeReader(fake).currentHost() == nil)
    }

    @Test("a web area at depth 10 is still found")
    func webAreaAtMaximumDepthIsFound() throws {
        let fake = FakeBrowserAccessibility()
        fake.elements[10] = ["AXFocusedWindow": 100]
        for depth in 0..<10 { fake.childMap[100 + depth] = [101 + depth] }
        fake.strings[110] = ["AXRole": "AXWebArea"]
        fake.urls[110] = ["AXURL": try #require(URL(string: "https://example.com/"))]
        #expect(makeReader(fake).currentHost() == "example.com")
    }

    @Test("the search stops when the time budget is spent")
    func searchStopsWhenBudgetIsSpent() throws {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, webAreaURL: try #require(URL(string: "https://example.com/")))
        fake.stepPerCall = .milliseconds(30)
        #expect(makeReader(fake).currentHost() == nil)
        #expect(fake.calls.count <= 5)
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
        let url = try #require(URL(string: "https://example.com/"))
        fake.onEnableManualAccessibility = { addWebTree(fake, webAreaURL: url) }
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: 10) })
        #expect(reader.currentHost() == "example.com")
    }

    @Test("a readable Chrome window never gets manual accessibility")
    func noManualAccessibilityWhenReadSucceeds() throws {
        let fake = FakeBrowserAccessibility()
        addWebTree(fake, windowDocument: try #require(URL(string: "https://example.com/")))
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

    @Test("remembered pids are bounded")
    func rememberedPIDsAreBounded() {
        let fake = FakeBrowserAccessibility()
        let box = PIDBox(1)
        let reader = makeReader(fake, front: { (bundleIdentifier: "com.google.Chrome", pid: box.pid) })
        for pid in 1...40 {
            box.pid = pid_t(pid)
            _ = reader.currentHost()
        }
        #expect(reader.manualAccessibilityPIDs.count <= 32)
    }
}
