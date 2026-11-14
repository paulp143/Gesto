import CoreGraphics
import Testing

@Suite("Help bar layout")
struct HelpBarLayoutTests {
    private let paddingX: CGFloat = 16
    private let paddingY: CGFloat = 10
    private let columnSpacing: CGFloat = 24
    private let rowSpacing: CGFloat = 4
    private let maximumWidth: CGFloat = 2000

    private func layout(sizes: [CGSize], maxWidth: CGFloat = 2000) -> HelpBarLayout {
        HelpBarLayout.make(
            entrySizes: sizes,
            paddingX: paddingX,
            paddingY: paddingY,
            columnSpacing: columnSpacing,
            rowSpacing: rowSpacing,
            maximumWidth: maxWidth
        )
    }

    @Test("single entry is padded")
    func singleEntryIsPadded() {
        let result = layout(sizes: [CGSize(width: 100, height: 18)])
        #expect(result.contentSize == CGSize(width: 132, height: 38))
        #expect(result.entryFrames == [CGRect(x: 16, y: 10, width: 100, height: 18)])
    }

    @Test("seven entries fill three columns top to bottom")
    func sevenEntriesFillThreeColumnsTopToBottom() {
        let sizes = Array(repeating: CGSize(width: 80, height: 18), count: 7)
        let result = layout(sizes: sizes)
        #expect(result.entryFrames.count == 7)
        #expect(result.entryFrames[0].origin.x == result.entryFrames[1].origin.x)
        #expect(result.entryFrames[1].origin.x == result.entryFrames[2].origin.x)
        #expect(result.entryFrames[3].origin.x == result.entryFrames[4].origin.x)
        #expect(result.entryFrames[4].origin.x == result.entryFrames[5].origin.x)
        #expect(result.entryFrames[3].origin.x > result.entryFrames[0].origin.x)
        #expect(result.entryFrames[6].origin.x > result.entryFrames[3].origin.x)
        #expect(result.entryFrames[6].origin.y == result.entryFrames[0].origin.y)
        #expect(result.entryFrames[0].origin.y > result.entryFrames[1].origin.y)
        #expect(result.entryFrames[1].origin.y > result.entryFrames[2].origin.y)
    }

    @Test("column width is the widest entry of its column")
    func columnWidthIsTheWidestEntryOfItsColumn() {
        let sizes = [
            CGSize(width: 50, height: 18),
            CGSize(width: 80, height: 18),
            CGSize(width: 60, height: 18),
            CGSize(width: 40, height: 18),
        ]
        let result = layout(sizes: sizes)
        #expect(result.entryFrames[0].width == 80)
        #expect(result.entryFrames[1].width == 80)
        #expect(result.entryFrames[2].width == 80)
        #expect(result.entryFrames[3].origin.x == CGFloat(16 + 80 + 24))
    }

    @Test("content height is three rows for more than two entries")
    func contentHeightIsThreeRowsForMoreThanTwoEntries() {
        let sizes = Array(repeating: CGSize(width: 50, height: 18), count: 5)
        let result = layout(sizes: sizes)
        #expect(result.contentSize.height == 82)
    }

    @Test("content height is one row for one entry")
    func contentHeightIsOneRowForOneEntry() {
        let result = layout(sizes: [CGSize(width: 50, height: 18)])
        #expect(result.contentSize.height == 38)
    }

    @Test("columns are capped to the maximum width")
    func columnsAreCappedToTheMaximumWidth() {
        let sizes = Array(repeating: CGSize(width: 500, height: 18), count: 6)
        let result = layout(sizes: sizes, maxWidth: 600)
        #expect(result.contentSize.width <= 600)
        for frame in result.entryFrames {
            #expect(frame.maxX <= result.contentSize.width - 16)
        }
    }

    @Test("values are whole points")
    func valuesAreWholePoints() {
        let sizes = [CGSize(width: 99.3, height: 17.6)]
        let result = layout(sizes: sizes)
        #expect(result.contentSize.width.rounded() == result.contentSize.width)
        #expect(result.contentSize.height.rounded() == result.contentSize.height)
        #expect(result.entryFrames[0].origin.x.rounded() == result.entryFrames[0].origin.x)
        #expect(result.entryFrames[0].origin.y.rounded() == result.entryFrames[0].origin.y)
        #expect(result.entryFrames[0].size.width.rounded() == result.entryFrames[0].size.width)
        #expect(result.entryFrames[0].size.height.rounded() == result.entryFrames[0].size.height)
    }

    @Test("empty input gives padding only")
    func emptyInputGivesPaddingOnly() {
        let result = layout(sizes: [])
        #expect(result.contentSize == CGSize(width: 32, height: 20))
        #expect(result.entryFrames.isEmpty)
    }
}
