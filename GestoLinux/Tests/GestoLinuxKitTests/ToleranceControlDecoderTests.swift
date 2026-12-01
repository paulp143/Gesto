import Testing
@testable import GestoLinuxKit

@Suite("Tolerance control decoder (issue #177)")
struct ToleranceControlDecoderTests {
    @Test func oneMessageRoundTrips() {
        var decoder = ToleranceControlDecoder()
        let result1 = decoder.append(ToleranceControlDecoder.encode(80))
        #expect(result1 == 80)
    }

    @Test func theEncodingIsTheLittleEndianBitPattern() {
        let bytes = ToleranceControlDecoder.encode(1)
        // 1.0 is 0x3FF0000000000000; little endian puts the low bytes first.
        #expect(bytes == [0, 0, 0, 0, 0, 0, 0xF0, 0x3F])
    }

    @Test func theNewestOfSeveralValuesWins() {
        var decoder = ToleranceControlDecoder()
        let bytes = ToleranceControlDecoder.encode(40) + ToleranceControlDecoder.encode(60) + ToleranceControlDecoder.encode(160)
        let result2 = decoder.append(bytes)
        #expect(result2 == 160)
    }

    @Test func aSplitMessageWaitsForItsRest() {
        var decoder = ToleranceControlDecoder()
        let bytes = ToleranceControlDecoder.encode(120)
        let result3 = decoder.append(bytes.prefix(3))
        #expect(result3 == nil)
        let result4 = decoder.append(bytes.dropFirst(3))
        #expect(result4 == 120)
        let result5 = decoder.append([])
        #expect(result5 == nil)
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, 0, -20])
    func unusableValuesAreIgnored(value: Double) {
        var decoder = ToleranceControlDecoder()
        let result6 = decoder.append(ToleranceControlDecoder.encode(value))
        #expect(result6 == nil)
    }

    @Test func anUnusableNewestValueKeepsTheLastUsableOne() {
        var decoder = ToleranceControlDecoder()
        let bytes = ToleranceControlDecoder.encode(40) + ToleranceControlDecoder.encode(.nan)
        let result7 = decoder.append(bytes)
        #expect(result7 == 40)
    }
}
