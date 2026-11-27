import Testing
@testable import GestoLinuxKit

@Suite("EvdevBitSet")
struct EvdevBitSetTests {
    @Test func bitPositionIsLittleEndianPerByte() {
        let set = EvdevBitSet(bytes: [0b0000_0010, 0b0000_0001])
        #expect(set.contains(1))
        #expect(set.contains(8))
        #expect(!set.contains(0))
        #expect(!set.contains(9))
    }

    @Test func bitsAndBytesRoundTrip() {
        let set = EvdevBitSet(bits: [0, 7, 8, 17])
        #expect(set.setBits == [0, 7, 8, 17])
        #expect(EvdevBitSet(bytes: [0b1000_0001, 0b0000_0001, 0b0000_0010]) == set)
    }

    @Test func setBitsAreSorted() {
        #expect(EvdevBitSet(bits: [17, 3, 9]).setBits == [3, 9, 17])
    }

    @Test func outOfRangeAndNegativeBitsAreFalse() {
        let set = EvdevBitSet(bytes: [0xFF])
        #expect(!set.contains(8))
        #expect(!set.contains(-1))
        #expect(EvdevBitSet(bits: [-4, 2]).setBits == [2])
    }
}
