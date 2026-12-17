import Foundation
import Testing

/// Counts the calls the detector makes to its file-system and bundle dependencies (issue #307).
@MainActor
private final class CallCounter {
    var bundleURL = 0
    var frameworkNames = 0
}

@MainActor
@Suite("Chromium app detector")
struct ChromiumAppDetectorTests {
    private func makeDetector(
        counter: CallCounter = CallCounter(),
        bundleURL: URL? = URL(filePath: "/Applications/X.app"),
        frameworks: [String] = [],
        directoryExists: @escaping @MainActor (URL) -> Bool = { _ in false }
    ) -> ChromiumAppDetector {
        ChromiumAppDetector(
            bundleURL: { _ in
                counter.bundleURL += 1
                return bundleURL
            },
            frameworkNames: { _ in
                counter.frameworkNames += 1
                return frameworks
            },
            directoryExists: directoryExists
        )
    }

    @Test func electronFrameworkIsDetected() {
        let detector = makeDetector(frameworks: ["Electron Framework.framework", "Squirrel.framework"])
        #expect(detector.usesChromiumAccessibility(bundleIdentifier: "org.example.app", pid: 10))
    }

    @Test func chromiumEmbeddedFrameworkIsDetected() {
        let detector = makeDetector(frameworks: ["Chromium Embedded Framework.framework"])
        #expect(detector.usesChromiumAccessibility(bundleIdentifier: "org.example.app", pid: 10))
    }

    @Test func chromiumBrowserFrameworkWithHelpersIsDetected() {
        let detector = makeDetector(
            frameworks: ["Microsoft Edge Framework.framework"],
            directoryExists: { $0.path.hasSuffix("Microsoft Edge Framework.framework/Helpers") }
        )
        #expect(detector.usesChromiumAccessibility(bundleIdentifier: "com.example.edge", pid: 10))
    }

    @Test func frameworkWithoutHelpersIsNotDetected() {
        let detector = makeDetector(frameworks: ["Foo Framework.framework", "Sparkle.framework"])
        #expect(!detector.usesChromiumAccessibility(bundleIdentifier: "org.example.app", pid: 10))
    }

    @Test func appleAppsAreNeverInspected() {
        let counter = CallCounter()
        let detector = makeDetector(counter: counter, frameworks: ["Electron Framework.framework"])
        #expect(!detector.usesChromiumAccessibility(bundleIdentifier: "com.apple.TextEdit", pid: 10))
        #expect(counter.bundleURL == 0)
    }

    @Test func knownBrowsersFollowTheirSwitch() {
        let counter = CallCounter()
        let detector = makeDetector(counter: counter)
        #expect(!detector.usesChromiumAccessibility(bundleIdentifier: "com.apple.Safari", pid: 10))
        #expect(detector.usesChromiumAccessibility(bundleIdentifier: "com.google.Chrome", pid: 11))
        #expect(detector.usesChromiumAccessibility(bundleIdentifier: "com.brave.Browser", pid: 12))
        #expect(counter.bundleURL == 0)
    }

    @Test func missingBundleURLGivesFalse() {
        let detector = makeDetector(bundleURL: nil, frameworks: ["Electron Framework.framework"])
        #expect(!detector.usesChromiumAccessibility(bundleIdentifier: "org.example.app", pid: 10))
        #expect(detector.cache.isEmpty)
    }

    @Test func decisionIsCachedPerPID() {
        let counter = CallCounter()
        let detector = makeDetector(counter: counter, frameworks: ["Electron Framework.framework"])
        _ = detector.usesChromiumAccessibility(bundleIdentifier: "org.example.app", pid: 10)
        _ = detector.usesChromiumAccessibility(bundleIdentifier: "org.example.app", pid: 10)
        #expect(counter.frameworkNames == 1)
    }

    @Test func reusedPIDWithAnotherBundleIsCheckedAgain() {
        let counter = CallCounter()
        let detector = makeDetector(counter: counter, frameworks: ["Electron Framework.framework"])
        _ = detector.usesChromiumAccessibility(bundleIdentifier: "a", pid: 10)
        _ = detector.usesChromiumAccessibility(bundleIdentifier: "b", pid: 10)
        #expect(counter.frameworkNames == 2)
    }

    @Test func cacheIsBounded() {
        let detector = makeDetector()
        for pid: pid_t in 100..<140 {
            _ = detector.usesChromiumAccessibility(bundleIdentifier: "org.example.app", pid: pid)
            #expect(detector.cache.count <= ChromiumAppDetector.maximumCachedPIDs)
        }
        #expect(detector.cache.count == 8)
    }

    @Test func defaultFileSystemDetectsElectronLayout() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "gesto-307-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let frameworks = root.appending(path: "X.app/Contents/Frameworks", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: frameworks.appending(path: "Electron Framework.framework", directoryHint: .isDirectory),
            withIntermediateDirectories: true
        )
        let detector = ChromiumAppDetector(bundleURL: { _ in root.appending(path: "X.app") })
        #expect(detector.usesChromiumAccessibility(bundleIdentifier: "org.example.app", pid: 10))
    }

    @Test func defaultFileSystemDetectsBrowserHelpers() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "gesto-307-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let withHelpers = root.appending(path: "X.app/Contents/Frameworks/Foo Browser Framework.framework/Helpers", directoryHint: .isDirectory)
        let withoutHelpers = root.appending(path: "Y.app/Contents/Frameworks/Bar Browser Framework.framework", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: withHelpers, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: withoutHelpers, withIntermediateDirectories: true)
        let detector = ChromiumAppDetector(bundleURL: { pid in
            pid == 10 ? root.appending(path: "X.app") : root.appending(path: "Y.app")
        })
        #expect(detector.usesChromiumAccessibility(bundleIdentifier: "org.example.app", pid: 10))
        #expect(!detector.usesChromiumAccessibility(bundleIdentifier: "org.example.other", pid: 11))
    }
}
