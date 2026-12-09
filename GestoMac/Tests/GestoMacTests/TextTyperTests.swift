import AppKit
import Testing

@MainActor
@Suite("Text typer chunks")
struct TextTyperTests {
    @Test func emptyTextGivesNoChunks() {
        #expect(CGEventTextTyper.chunks("").isEmpty)
    }

    @Test func chunksHoldAtMostTwentyUnits() {
        let chunks = CGEventTextTyper.chunks(String(repeating: "a", count: 45))
        #expect(chunks.map(\.count) == [20, 20, 5])
    }

    @Test func surrogatePairsAreNotSplit() {
        // "😀" is two UTF-16 units; ten fill one chunk exactly, the eleventh starts the next.
        let chunks = CGEventTextTyper.chunks(String(repeating: "😀", count: 11))
        #expect(chunks.map(\.count) == [20, 2])
        #expect(String(decoding: chunks.flatMap { $0 }, as: UTF16.self) == String(repeating: "😀", count: 11))
    }

    @Test func emojiClusterIsNotSplit() {
        // One family emoji is a single character of 8 UTF-16 units. Three do not fit into 20 units.
        let family = "👨‍👩‍👧"
        let chunks = CGEventTextTyper.chunks(family + family + family + "ab")
        #expect(chunks.map(\.count) == [16, 10])
        #expect(String(decoding: chunks.flatMap { $0 }, as: UTF16.self) == family + family + family + "ab")
    }

    @Test func characterLongerThanOneEventIsDropped() {
        // "a" with 25 combining marks is one character of 26 units: it can never fit, so it is dropped.
        let oversized = "a" + String(repeating: "\u{0301}", count: 25)
        let chunks = CGEventTextTyper.chunks("x" + oversized + "y")
        #expect(chunks.count == 1)
        #expect(String(decoding: chunks.flatMap { $0 }, as: UTF16.self) == "xy")
    }

    @Test func typeSendsEveryChunkInOrder() {
        var sent: [[UInt16]] = []
        let typer = CGEventTextTyper(post: { sent.append($0) })
        typer.type(String(repeating: "b", count: 25))
        #expect(sent.map(\.count) == [20, 5])
    }
}
