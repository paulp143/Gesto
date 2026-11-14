import Foundation
import GestoCore
import Testing

@Suite("LauncherAppReader")
struct LauncherAppReaderTests {
    /// Creates `<temp>/<name>.app/Contents/Info.plist` with `plist` and removes it when `body` ends.
    private func withApp(named name: String, plist: [String: Any], _ body: (URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("GestoLauncherAppReaderTests-\(UUID().uuidString)", isDirectory: true)
        let app = root.appendingPathComponent("\(name).app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        try body(app)
    }

    @Test func readsIdentifierAndNameWithoutTheAppSuffix() throws {
        try withApp(named: "Fancy", plist: ["CFBundleIdentifier": "com.test.fancy"]) { url in
            #expect(LauncherAppReader.launcherApp(atBundleURL: url)
                == LauncherApp(bundleIdentifier: "com.test.fancy", name: "Fancy"))
        }
    }

    @Test func aBundleWithoutIdentifierGivesNil() throws {
        try withApp(named: "Anon", plist: ["CFBundleName": "Anon"]) { url in
            #expect(LauncherAppReader.launcherApp(atBundleURL: url) == nil)
        }
    }

    @Test func aPlainFolderGivesNil() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("GestoLauncherAppReaderTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(LauncherAppReader.launcherApp(atBundleURL: folder) == nil)
    }

    @Test func aMissingPathGivesNil() {
        #expect(LauncherAppReader.launcherApp(atBundleURL: URL(fileURLWithPath: "/nonexistent/X.app")) == nil)
    }
}
