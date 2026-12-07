import Testing
@testable import GestoLinuxKit

@Suite("UstarHeader")
struct UstarHeaderTests {
    @Test("a file header and a directory header are read")
    func parsesAFileAndADirectoryHeader() {
        let file = UstarHeader.parse(UstarTestBlocks.header(name: "gesto-1.2.3/bin/gesto", size: 1234))
        #expect(file == .entry(UstarEntry(path: "gesto-1.2.3/bin/gesto", kind: .file, size: 1234)))
        let directory = UstarHeader.parse(UstarTestBlocks.header(name: "gesto-1.2.3/bin/", type: UInt8(ascii: "5")))
        #expect(directory == .entry(UstarEntry(path: "gesto-1.2.3/bin", kind: .directory, size: 0)))
        let nulType = UstarHeader.parse(UstarTestBlocks.header(name: "a", type: 0, size: 1))
        #expect(nulType == .entry(UstarEntry(path: "a", kind: .file, size: 1)))
    }

    @Test("a block of the wrong length is invalid")
    func wrongLength() {
        #expect(UstarHeader.parse([UInt8](repeating: 1, count: 511)) == .invalid)
        #expect(UstarHeader.parse([]) == .invalid)
    }

    @Test("a bad checksum is invalid")
    func aBadChecksumIsInvalid() {
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", corruptChecksum: true)) == .invalid)
    }

    @Test("only the POSIX magic with version 00 is accepted")
    func onlyPosixUstarMagicIsAccepted() {
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a")) != .invalid)
        // The old GNU magic: its prefix field holds other data, so it is refused.
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", magic: Array("ustar  ".utf8) + [0])) == .invalid)
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", magic: Array("ustar\u{0}01".utf8))) == .invalid)
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", magic: Array("ustaR".utf8) + [0, 0x30, 0x30])) == .invalid)
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", magic: [0, 0, 0, 0, 0, 0, 0, 0])) == .invalid)
    }

    @Test("a regular file whose name ends in a slash is invalid, a folder with one is not")
    func trailingSlashOnlyMarksFolders() {
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "share/gesto/update-key.gpg/")) == .invalid)
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "share/gesto/", type: UInt8(ascii: "5"))) == .entry(
            UstarEntry(path: "share/gesto", kind: .directory, size: 0)
        ))
    }

    @Test("links, devices, fifos, pax and GNU types are invalid", arguments: ["1", "2", "3", "4", "6", "7", "x", "g", "L", "K"])
    func linkDeviceFifoPaxAndGnuTypesAreInvalid(type: String) {
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", type: type.utf8.first!)) == .invalid)
    }

    @Test("a block of zeros ends the archive")
    func twoZeroBlocksEndTheArchive() {
        #expect(UstarHeader.parse([UInt8](repeating: 0, count: 512)) == .endOfArchive)
    }

    @Test("base-256 and malformed sizes are invalid")
    func base256SizesAreInvalid() {
        var base256 = [UInt8](repeating: 0, count: 12)
        base256[0] = 0x80
        base256[11] = 5
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", sizeField: base256)) == .invalid)
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", sizeField: Array("0000000009\0\0".utf8))) == .invalid)
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", sizeField: [UInt8](repeating: 0, count: 12))) == .invalid)
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", sizeField: Array("77777777777\0".utf8))) != .invalid)
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "a", sizeField: Array("0007 0007 00".utf8))) == .invalid)
    }

    @Test("a directory with a size is invalid")
    func aDirectoryWithASizeIsInvalid() {
        #expect(UstarHeader.parse(UstarTestBlocks.header(name: "d", type: UInt8(ascii: "5"), size: 10)) == .invalid)
    }

    @Test("prefix and name are joined, invalid UTF-8 is rejected")
    func prefixAndNameAreJoined() {
        let parsed = UstarHeader.parse(UstarTestBlocks.header(name: "file", prefix: "gesto-1.2.3/share"))
        #expect(parsed == .entry(UstarEntry(path: "gesto-1.2.3/share/file", kind: .file, size: 0)))
        var block = UstarTestBlocks.header(name: "ab")
        block[0] = 0xFF
        // The checksum no longer matches, so fix it up to test the UTF-8 rule on its own.
        for index in 148..<156 { block[index] = 0x20 }
        let sum = block.reduce(0) { $0 + Int($1) }
        for (index, byte) in Array((String(sum, radix: 8) + "\0").utf8).enumerated() { block[148 + index] = byte }
        #expect(UstarHeader.parse(block) == .invalid)
    }

    @Test("data blocks round up to 512 bytes")
    func dataBlocks() {
        #expect(UstarHeader.dataBlocks(forSize: 0) == 0)
        #expect(UstarHeader.dataBlocks(forSize: 1) == 1)
        #expect(UstarHeader.dataBlocks(forSize: 512) == 1)
        #expect(UstarHeader.dataBlocks(forSize: 513) == 2)
    }
}
