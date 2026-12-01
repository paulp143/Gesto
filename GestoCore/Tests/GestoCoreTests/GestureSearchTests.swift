import Testing
@testable import GestoCore

@Suite("Gesture search (issue #177)")
struct GestureSearchTests {
    private func matches(_ query: String, _ gesture: Gesture, title: String = "") -> Bool {
        GestureSearchQuery(query).matches(gesture: gesture, actionTitle: title)
    }

    @Test func emptyAndBlankQueriesMatchEverything() {
        #expect(GestureSearchQuery("").isEmpty)
        #expect(GestureSearchQuery("   ").isEmpty)
        #expect(matches("", Gesture(.up), title: "Rückgängig"))
        #expect(matches("  ", Gesture(.up), title: "Rückgängig"))
        #expect(!GestureSearchQuery("a").isEmpty)
    }

    @Test func arrowsMatchAContiguousRunOfDirections() {
        #expect(matches("↓→", Gesture(.down, .right)))
        #expect(matches("↓→", Gesture(.up, .down, .right)))
        #expect(!matches("↓→", Gesture(.right, .down)))
        #expect(!matches("↓→", Gesture(.down, .left, .right)))
    }

    @Test func arrowsWorkWithSeparators() {
        #expect(matches("↓ →", Gesture(.down, .right)))
        #expect(matches("↓,→", Gesture(.down, .right)))
        #expect(matches("↓-→", Gesture(.down, .right)))
    }

    @Test func directionWordsMatchTheirDirection() {
        #expect(matches("rechts", Gesture(.right)))
        #expect(matches("links", Gesture(.left)))
        #expect(matches("hoch", Gesture(.up)))
        #expect(matches("runter", Gesture(.down)))
        #expect(!matches("rechts", Gesture(.left)))
        #expect(matches("oben", Gesture(.up, .left)))
        #expect(matches("unten", Gesture(.down)))
        #expect(matches("right", Gesture(.right)))
    }

    @Test func wordsCanBeChainedWithCommaOrDann() {
        #expect(matches("runter, rechts", Gesture(.down, .right)))
        #expect(matches("runter dann rechts", Gesture(.down, .right)))
        #expect(!matches("runter dann rechts", Gesture(.right, .down)))
    }

    @Test func wordsAndArrowsCanBeMixed() {
        #expect(matches("runter →", Gesture(.down, .right)))
    }

    @Test func titlesMatchCaseAndAccentInsensitively() {
        #expect(matches("zurück", Gesture(.left), title: "Zurück"))
        #expect(matches("zuruck", Gesture(.left), title: "Zurück"))
        #expect(matches("ZURÜCK", Gesture(.left), title: "Zurück"))
        #expect(matches("rück", Gesture(.up), title: "Rückgängig"))
    }

    @Test func aTitleMatchDoesNotNeedDirectionWords() {
        #expect(matches("tab", Gesture(.up), title: "Tab schließen"))
        #expect(!matches("tab", Gesture(.up), title: "Rückgängig"))
    }

    @Test func aDirectionWordAlsoMatchesTitlesContainingIt() {
        // "ab" means down and is also part of "Tab schließen": both readings count.
        #expect(matches("ab", Gesture(.down), title: "Rückgängig"))
        #expect(matches("ab", Gesture(.up), title: "Tab schließen"))
        #expect(!matches("ab", Gesture(.up), title: "Rückgängig"))
    }

    @Test func unknownTextMatchesNothing() {
        #expect(!matches("xyz", Gesture(.down, .right), title: "Tab schließen"))
    }

    @Test func caseDoesNotMatter() {
        #expect(matches("RECHTS", Gesture(.right)))
        #expect(matches("Runter Dann Rechts", Gesture(.down, .right)))
    }

    @Test func aMixedQueryIsNotReadAsDirections() {
        // "rechts xyz" contains a word that is no direction, so it only searches the title.
        #expect(!matches("rechts xyz", Gesture(.right), title: "Vor"))
        #expect(matches("rechts xyz", Gesture(.right), title: "Fenster rechts xyz"))
    }

    @Test func aRunLongerThanTheGestureNeverMatches() {
        #expect(!matches("↓→↑", Gesture(.down, .right)))
    }
}
