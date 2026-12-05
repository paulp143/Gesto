#if os(Linux)
import Foundation

/// Writes small ustar archives for the verifier tests (issue #206), gzip-compressed, with entry kinds a real
/// release never has, so the negative tests can feed the verifier symlinks and `..` paths.
enum TestTarWriter {
    struct Item {
        var path: String
        var type: UInt8 = UInt8(ascii: "0")
        var data: [UInt8] = []
        var mode = 0o755
        var linkName = ""

        static func file(_ path: String, _ text: String = "x", mode: Int = 0o644) -> Item {
            Item(path: path, data: Array(text.utf8), mode: mode)
        }

        static func directory(_ path: String) -> Item {
            Item(path: path, type: UInt8(ascii: "5"), mode: 0o755)
        }

        static func symlink(_ path: String, to target: String) -> Item {
            Item(path: path, type: UInt8(ascii: "2"), mode: 0o777, linkName: target)
        }
    }

    /// The release layout for `version`: the required files, the binaries executable.
    static func releaseItems(version: String, versionText: String? = nil, omitting: Set<String> = [], nonExecutable: Set<String> = []) -> [Item] {
        let top = "gesto-\(version)"
        var items = [Item.directory(top), .directory("\(top)/bin"), .directory("\(top)/share"), .directory("\(top)/share/gesto")]
        let required = [
            "bin/gesto", "bin/gesto-agent", "bin/gesto-settings", "bin/gesto-update",
            "share/gesto/version", "share/gesto/update-key.gpg", "share/gesto/update-key.fingerprint",
            "share/gesto/setup-permissions.sh", "install-user.sh",
        ]
        for name in required where !omitting.contains(name) {
            let text = name == "share/gesto/version" ? (versionText ?? version + "\n") : "content of \(name)"
            let executable = name.hasPrefix("bin/") && !nonExecutable.contains(name)
            items.append(.file("\(top)/\(name)", text, mode: executable ? 0o755 : 0o644))
        }
        return items
    }

    /// An uncompressed tar file with two end blocks.
    static func tar(_ items: [Item]) -> Data {
        var bytes: [UInt8] = []
        for item in items {
            bytes += header(item)
            bytes += item.data
            bytes += [UInt8](repeating: 0, count: (512 - item.data.count % 512) % 512)
        }
        bytes += [UInt8](repeating: 0, count: 1024)
        return Data(bytes)
    }

    /// `<name>.tar.gz` written into `directory`; `gzip -n` keeps the output free of the timestamp.
    static func writeArchive(_ items: [Item], to url: URL) throws {
        let plain = url.deletingPathExtension()
        try tar(items).write(to: plain)
        let gzip = Process()
        gzip.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        gzip.arguments = ["-n", "-f", plain.path]
        try gzip.run()
        gzip.waitUntilExit()
        guard gzip.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
        // gzip writes `<plain>.gz`; the caller names the archive `<x>.tar.gz`, so `plain` is `<x>.tar`.
        guard FileManager.default.fileExists(atPath: url.path) else { throw CocoaError(.fileNoSuchFile) }
    }

    private static func header(_ item: Item) -> [UInt8] {
        var block = [UInt8](repeating: 0, count: 512)
        func put(_ bytes: [UInt8], at offset: Int) { for (index, byte) in bytes.enumerated() { block[offset + index] = byte } }
        func octal(_ value: Int, width: Int) -> [UInt8] {
            let digits = Array(String(value, radix: 8).utf8)
            return [UInt8](repeating: UInt8(ascii: "0"), count: width - 1 - digits.count) + digits
        }
        put(Array(item.path.utf8), at: 0)
        put(octal(item.mode, width: 8), at: 100)
        put(octal(item.data.count, width: 12), at: 124)
        block[156] = item.type
        put(Array(item.linkName.utf8), at: 157)
        put(Array("ustar".utf8) + [0, UInt8(ascii: "0"), UInt8(ascii: "0")], at: 257)
        for index in 148..<156 { block[index] = 0x20 }
        let sum = block.reduce(0) { $0 + Int($1) }
        put(Array(String(sum, radix: 8).utf8), at: 148)
        return block
    }
}
#endif
