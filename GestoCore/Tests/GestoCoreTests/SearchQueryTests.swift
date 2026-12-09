import Testing
@testable import GestoCore

@Suite("SearchQuery")
struct SearchQueryTests {
    @Test func emptyIsNil() {
        #expect(SearchQuery(selection: "") == nil)
    }

    @Test func whitespaceOnlyIsNil() {
        #expect(SearchQuery(selection: " \n\t  \r\n ") == nil)
    }

    @Test func controlCharactersOnlyIsNil() {
        #expect(SearchQuery(selection: "\u{0}\u{7}\u{1B}") == nil)
    }

    @Test func newlinesAndTabsBecomeSpaces() {
        #expect(SearchQuery(selection: "a\nb\tc")?.text == "a b c")
    }

    @Test func runsOfWhitespaceCollapseToOneSpace() {
        #expect(SearchQuery(selection: "a     b \n\n c")?.text == "a b c")
    }

    @Test func trimsLeadingAndTrailingWhitespace() {
        #expect(SearchQuery(selection: "  hallo welt \n")?.text == "hallo welt")
    }

    @Test func controlCharactersBecomeSpaces() {
        #expect(SearchQuery(selection: "a\u{0}b")?.text == "a b")
    }

    @Test func keepsUmlautsAndAccents() {
        #expect(SearchQuery(selection: "Größe Café")?.text == "Größe Café")
    }

    @Test func truncatesTo200Characters() {
        let long = String(repeating: "a", count: 1_000)
        #expect(SearchQuery(selection: long)?.text.count == SearchQuery.maximumLength)
    }

    @Test func doesNotSplitEmojiClusterAtTheLimit() {
        // One family emoji is a single Character made of several scalars.
        let family = "👨‍👩‍👧"
        let selection = String(repeating: "a", count: 199) + family + "x"
        let text = SearchQuery(selection: selection)?.text
        #expect(text == String(repeating: "a", count: 199) + family)
        #expect(text?.count == SearchQuery.maximumLength)
    }

    @Test func trimsSpaceLeftAtTheLimit() {
        // 199 letters, a space and a letter: the cut falls on the space, which must not remain.
        let selection = String(repeating: "a", count: 199) + " b"
        #expect(SearchQuery(selection: selection)?.text == String(repeating: "a", count: 199))
    }

    @Test func keepsShortInputUnchanged() {
        #expect(SearchQuery(selection: "swift concurrency")?.text == "swift concurrency")
    }
}
