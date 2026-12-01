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
}
