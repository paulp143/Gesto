@testable import GestoLinuxKit

/// Builds 512-byte ustar header blocks for the tests.
enum UstarTestBlocks {
    static func header(
        name: String,
        prefix: String = "",
        type: UInt8 = UInt8(ascii: "0"),
        size: Int = 0,
        magic: [UInt8] = Array("ustar".utf8) + [0, UInt8(ascii: "0"), UInt8(ascii: "0")],
        sizeField: [UInt8]? = nil,
        corruptChecksum: Bool = false
    ) -> [UInt8] {
        var block = [UInt8](repeating: 0, count: 512)
        put(Array(name.utf8), at: 0, into: &block)
        put(octalField(0o644, width: 8), at: 100, into: &block)
        put(sizeField ?? octalField(size, width: 12), at: 124, into: &block)
        block[156] = type
        put(magic, at: 257, into: &block)
        put(Array(prefix.utf8), at: 345, into: &block)
        for index in 148..<156 { block[index] = 0x20 }
        let sum = block.reduce(0) { $0 + Int($1) } + (corruptChecksum ? 1 : 0)
        put(Array(String(sum, radix: 8).utf8), at: 148, into: &block)
        return block
    }

    static func entry(_ path: String, _ kind: UstarEntry.Kind = .file, size: Int = 1) -> UstarEntry {
        UstarEntry(path: path, kind: kind, size: size)
    }

    private static func octalField(_ value: Int, width: Int) -> [UInt8] {
        let digits = Array(String(value, radix: 8).utf8)
        return [UInt8](repeating: UInt8(ascii: "0"), count: width - 1 - digits.count) + digits
    }

    private static func put(_ bytes: [UInt8], at offset: Int, into block: inout [UInt8]) {
        for (index, byte) in bytes.enumerated() { block[offset + index] = byte }
    }
}
