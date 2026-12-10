import GestoAgentProtocol
import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("SearchMenuSession")
struct SearchMenuSessionTests {
    private static let items = [
        SearchMenuItem(title: "Google", kind: .web(urlTemplate: "https://www.google.com/search?q=%s")),
        SearchMenuItem(title: "Dateien", kind: .files),
    ]

    private static func bytes(_ text: String) -> [UInt8] { Array(text.utf8) }

    private static func begun() -> (SearchMenuSession, UInt64) {
        var session = SearchMenuSession()
        let token = session.begin(items)
        return (session, token)
    }

    @Test func aReadWithAStaleTokenIsDropped() {
        var (session, token) = Self.begun()
        #expect(session.selectionRead(token: token &+ 1, bytes: Self.bytes("a"), truncated: false) == nil)
        #expect(!session.isShowingQuery)
    }

    @Test func noBytesMeansNoMenu() {
        var (session, token) = Self.begun()
        #expect(session.selectionRead(token: token, bytes: nil, truncated: false) == nil)
    }

    @Test func whitespaceOnlyMeansNoMenu() {
        var (session, token) = Self.begun()
        #expect(session.selectionRead(token: token, bytes: Self.bytes("  \n\t "), truncated: false) == nil)
        #expect(!session.isShowingQuery)
    }

    @Test func aMenuWithoutRowsShowsNothing() {
        var session = SearchMenuSession()
        let token = session.begin([])
        #expect(session.selectionRead(token: token, bytes: Self.bytes("a"), truncated: false) == nil)
    }

    @Test func aCutCharacterAtTheEndIsDropped() {
        #expect(PrimarySelectionText.text(from: [0x61, 0xC3], truncated: true) == "a")
        #expect(PrimarySelectionText.text(from: [0x61, 0xE2, 0x82], truncated: true) == "a")
        #expect(PrimarySelectionText.text(from: [0x61, 0xF0, 0x9F, 0x98], truncated: true) == "a")
        #expect(PrimarySelectionText.text(from: Self.bytes("aß"), truncated: true) == "aß")
        #expect(PrimarySelectionText.text(from: [0x61, 0xC3], truncated: false) == nil)
    }

    @Test func invalidUTF8InTheMiddleMeansNoMenu() {
        var (session, token) = Self.begun()
        #expect(session.selectionRead(token: token, bytes: [0x61, 0xFF, 0x62], truncated: false) == nil)
        #expect(PrimarySelectionText.text(from: [0x61, 0xFF, 0x62], truncated: true) == nil)
    }

    @Test func readingReturnsTheTitles() {
        var (session, token) = Self.begun()
        #expect(session.selectionRead(token: token, bytes: Self.bytes("Straße"), truncated: false) == ["Google", "Dateien"])
        #expect(session.isShowingQuery)
    }

    @Test func aWebChoiceIsTheEncodedURL() {
        var (session, token) = Self.begun()
        _ = session.selectionRead(token: token, bytes: Self.bytes("a b&c"), truncated: false)
        #expect(session.choose(index: 0) == .web(urlString: "https://www.google.com/search?q=a%20b%26c"))
    }

    @Test func aFilesChoiceIsTheText() {
        var (session, token) = Self.begun()
        _ = session.selectionRead(token: token, bytes: Self.bytes("  Straße \n ü "), truncated: false)
        #expect(session.choose(index: 1) == .files(text: "Straße ü"))
    }

    @Test func chooseClosesTheMenu() {
        var (session, token) = Self.begun()
        _ = session.selectionRead(token: token, bytes: Self.bytes("a"), truncated: false)
        #expect(session.choose(index: 0) != nil)
        #expect(session.choose(index: 0) == nil)
        #expect(!session.isShowingQuery)
    }

    @Test func closeMakesTheTokenStale() {
        var (session, token) = Self.begun()
        session.close()
        #expect(session.selectionRead(token: token, bytes: Self.bytes("a"), truncated: false) == nil)
    }

    @Test func anIndexOutOfRangeChoosesNothingAndStillCloses() {
        var (session, token) = Self.begun()
        _ = session.selectionRead(token: token, bytes: Self.bytes("a"), truncated: false)
        #expect(session.choose(index: 2) == nil)
        #expect(session.choose(index: -1) == nil)
        #expect(!session.isShowingQuery)
    }

    @Test func chooseWithoutAQueryChoosesNothing() {
        var (session, _) = Self.begun()
        #expect(session.choose(index: 0) == nil)
    }

    @Test func aTemplateWithAnotherSchemeChoosesNothing() {
        var session = SearchMenuSession()
        let token = session.begin([SearchMenuItem(title: "FTP", kind: .web(urlTemplate: "ftp://example.com/?q=%s"))])
        _ = session.selectionRead(token: token, bytes: Self.bytes("a"), truncated: false)
        #expect(session.choose(index: 0) == nil)
    }

    @Test func aLongSelectionIsCutToTheQueryLimit() {
        var (session, token) = Self.begun()
        let bytes = [UInt8](repeating: 0x61, count: PrimarySelectionText.maximumBytes)
        #expect(session.selectionRead(token: token, bytes: bytes, truncated: true) != nil)
        #expect(session.choose(index: 1) == .files(text: String(repeating: "a", count: SearchQuery.maximumLength)))
    }

    @Test func aFullLengthQueryOfThreeByteCharactersStillFitsTheWire() {
        var (session, token) = Self.begun()
        let text = String(repeating: "€", count: SearchQuery.maximumLength)
        #expect(session.selectionRead(token: token, bytes: Self.bytes(text), truncated: false) != nil)
        #expect(session.choose(index: 1) == .files(text: text))
    }

    @Test func aQueryBeyondTheWireLimitIsNotTypable() {
        var (session, token) = Self.begun()
        // One letter with three combining acute accents is 7 bytes; 200 of them are 1400 bytes.
        let text = String(repeating: "a\u{0301}\u{0301}\u{0301}", count: SearchQuery.maximumLength)
        #expect(text.utf8.count > AgentWireFormat.maximumQueryBytes)
        #expect(session.selectionRead(token: token, bytes: Self.bytes(text), truncated: false) != nil)
        #expect(session.choose(index: 1) == .filesNotTypable)
    }
}
