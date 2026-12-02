import Foundation

/// Builds small apps and zip archives for the update verification tests (issue #194). Everything happens in a
/// folder the test makes and removes. Apps are signed ad-hoc (`codesign --sign -`), which needs no certificate
/// and never touches a keychain.
enum SignedAppFixture {
    struct ToolFailure: Error, CustomStringConvertible {
        let description: String
    }

    /// A new empty folder below the temporary directory.
    static func makeFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("gesto-verify-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// `<directory>/<name>.app` with a copy of /usr/bin/true as executable and an Info.plist, ad-hoc signed with
    /// the hardened runtime unless `signed` is false.
    static func makeApp(
        in directory: URL,
        name: String = "Gesto",
        identifier: String = "com.gesto.test",
        version: String = "1.2.3",
        signed: Bool = true
    ) throws -> URL {
        let app = directory.appendingPathComponent("\(name).app")
        let macOS = app.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        let executable = macOS.appendingPathComponent(name)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        try writeInfoPlist(of: app, name: name, identifier: identifier, version: version)
        if signed {
            try run("/usr/bin/codesign", ["--force", "--sign", "-", "--options", "runtime", app.path])
        }
        return app
    }

    static func writeInfoPlist(of app: URL, name: String = "Gesto", identifier: String = "com.gesto.test", version: String) throws {
        let info: [String: Any] = [
            "CFBundleExecutable": name,
            "CFBundleIdentifier": identifier,
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": version,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: app.appendingPathComponent("Contents/Info.plist"))
    }

    /// Appends one byte to the executable, which breaks a signature that was made before.
    static func tamperWithExecutable(of app: URL, name: String = "Gesto") throws {
        let handle = try FileHandle(forWritingTo: app.appendingPathComponent("Contents/MacOS/\(name)"))
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data([0x78]))
    }

    /// `ditto -c -k`, the way the release archive is made. With `keepParent` the item itself is the top level
    /// entry; without it a folder's content is.
    static func zip(_ item: URL, to archive: URL, keepParent: Bool = true) throws {
        try run("/usr/bin/ditto", ["-c", "-k"] + (keepParent ? ["--keepParent"] : []) + [item.path, archive.path])
    }

    /// Runs a tool and throws if its exit status is not 0.
    static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        let output = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let text = String(decoding: output, as: UTF8.self)
            throw ToolFailure(description: "\(tool) \(arguments.joined(separator: " ")) failed: \(text)")
        }
    }

    /// One entry of a hand-made zip archive.
    struct RawZipEntry {
        let path: String
        let data: Data
        var isSymbolicLink = false
    }

    /// Writes a zip archive byte by byte (stored, no compression), so a test can put in entries that no packing
    /// tool would make: paths with "..", absolute paths, symbolic links with files behind them.
    static func writeRawZip(_ entries: [RawZipEntry], to archive: URL) throws {
        var body = Data()
        var directory = Data()
        func append16(_ value: Int, to data: inout Data) { data.append(contentsOf: [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF)]) }
        func append32(_ value: UInt32, to data: inout Data) {
            data.append(contentsOf: [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8(value >> 24)])
        }
        for entry in entries {
            let name = Data(entry.path.utf8)
            let crc = crc32(entry.data)
            let offset = UInt32(body.count)
            append32(0x0403_4B50, to: &body)
            append16(20, to: &body); append16(0, to: &body); append16(0, to: &body)
            append16(0, to: &body); append16(0x21, to: &body)
            append32(crc, to: &body); append32(UInt32(entry.data.count), to: &body); append32(UInt32(entry.data.count), to: &body)
            append16(name.count, to: &body); append16(0, to: &body)
            body.append(name); body.append(entry.data)

            let mode: UInt32 = entry.isSymbolicLink ? 0o120777 : 0o100644
            append32(0x0201_4B50, to: &directory)
            append16((3 << 8) | 20, to: &directory); append16(20, to: &directory)
            append16(0, to: &directory); append16(0, to: &directory); append16(0, to: &directory); append16(0x21, to: &directory)
            append32(crc, to: &directory); append32(UInt32(entry.data.count), to: &directory); append32(UInt32(entry.data.count), to: &directory)
            append16(name.count, to: &directory); append16(0, to: &directory); append16(0, to: &directory)
            append16(0, to: &directory); append16(0, to: &directory)
            append32(mode << 16, to: &directory)
            append32(offset, to: &directory)
            directory.append(name)
        }
        var end = Data()
        append32(0x0605_4B50, to: &end)
        append16(0, to: &end); append16(0, to: &end)
        append16(entries.count, to: &end); append16(entries.count, to: &end)
        append32(UInt32(directory.count), to: &end); append32(UInt32(body.count), to: &end)
        append16(0, to: &end)
        try (body + directory + end).write(to: archive)
    }

    /// CRC-32 as zip uses it (polynomial 0xEDB88320).
    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1 }
        }
        return ~crc
    }
}
