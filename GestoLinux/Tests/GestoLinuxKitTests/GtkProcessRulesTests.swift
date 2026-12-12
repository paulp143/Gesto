import Foundation
import Testing

/// Rules for the GTK processes (issue #172) and the whole Linux layer, checked by scanning the sources.
///
/// The GTK processes run the GLib main loop on the main thread, so the Dispatch main queue is never
/// drained there: `@MainActor`, `Task { }`, `DispatchQueue` or `dispatchMain` would silently never run.
/// Gesto also makes no network calls (CLAUDE.md, privacy).
@Suite("GTK process rules")
struct GtkProcessRulesTests {
    /// Executables that run a GLib main loop. Missing directories pass (they are added step by step).
    static let gtkProcessDirectories = [
        "Desktop/Sources/GestoLinuxAgent",
        "Desktop/Sources/GestoLinuxSettings",
    ]
    static let forbiddenInGtkProcesses = ["@MainActor", "Task {", "DispatchQueue", "dispatchMain"]
    static let forbiddenNetworkAPIs = [
        "URLSession", "NSURLConnection", "AF_INET", "AF_INET6", "getaddrinfo", "getifaddrs", "socket(",
        "g_socket_client", "g_network", "gtk_show_uri", "launch_default_for_uri", "libcurl", "WebKit",
    ]

    /// The only file that may open a URI (issue #230); the path is relative to the package root.
    static let webSearchSource = "Desktop/Sources/CGestoGtk/gesto_search.c"

    /// The GestoLinux package directory.
    static let packageRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    static func sourceFiles(under relativePath: String) throws -> [URL] {
        let directory = packageRoot.appendingPathComponent(relativePath)
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        return enumerator.compactMap { $0 as? URL }.filter { ["swift", "c", "h"].contains($0.pathExtension) }
    }

    @Test func gtkProcessesUseNoSwiftConcurrency() throws {
        for directory in Self.gtkProcessDirectories {
            let files = try Self.sourceFiles(under: directory)
            #expect(!files.isEmpty, "no sources found under \(directory); the scan would pass without checking anything")
            for url in files {
                let text = try String(contentsOf: url, encoding: .utf8)
                for token in Self.forbiddenInGtkProcesses {
                    #expect(!text.contains(token), "\(url.lastPathComponent) uses \(token)")
                }
            }
        }
    }

    /// `pkexec` runs the setup script as root; where that script lives must not depend on `GESTO_DATA_DIR`.
    @Test func pkexecScriptPathIgnoresTheEnvironment() throws {
        let url = Self.packageRoot.appendingPathComponent("Desktop/Sources/GestoLinuxSettings/GeneralPane.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        let start = try #require(text.range(of: "private func runSetup()"))
        let tail = text[start.lowerBound...]
        let end = tail.range(of: "\n    }\n")?.upperBound ?? tail.endIndex
        let function = String(tail[..<end])
        #expect(function.contains("\"/usr/bin/pkexec\""))
        #expect(function.contains("LinuxAccessSetup.scriptPath"))
        #expect(function.contains("rootOwnedScript"))
        #expect(!function.contains("dataDirectory"))
    }

    /// The one exception is the opt-in update helper (issues #202, #207): `Sources/GestoLinuxUpdate` is the only
    /// place with network code, and `NetworkFreeDaemonTests` keeps it out of the daemon.
    @Test func linuxLayerMakesNoNetworkCalls() throws {
        let updateTarget = Self.packageRoot.appendingPathComponent("Sources/GestoLinuxUpdate").path + "/"
        let files = try (Self.sourceFiles(under: "Sources") + Self.sourceFiles(under: "Desktop/Sources"))
            .filter { !$0.path.hasPrefix(updateTarget) }
        #expect(!files.isEmpty)
        for url in files {
            let text = try String(contentsOf: url, encoding: .utf8)
            for token in Self.forbiddenNetworkAPIs {
                if token == "socket(", url.lastPathComponent == "UnixDomainSocket.swift" { continue }
                // The one exception for web search (issue #230): the search menu hands a validated http(s) search URL
                // to the default browser, and only in this file. `webSearchIsTheOnlyURIOpener` below pins that down.
                if token == "launch_default_for_uri", url.path.hasSuffix(Self.webSearchSource) { continue }
                #expect(!text.contains(token), "\(url.lastPathComponent) uses \(token)")
            }
        }
    }

    /// `UnixDomainSocket.swift` is exempt from the `socket(` rule above because it creates the local socket of the
    /// update hub; it must stay local: `AF_UNIX` and none of the internet address families.
    /// The status probe reads /proc/locks and never takes the daemon's lock. A probe that locks the file could make a
    /// daemon that starts at the same moment exit as "already running" (issue #252).
    @Test func daemonProbeNeverTakesTheLock() throws {
        let url = Self.packageRoot.appendingPathComponent("Sources/GestoLinuxSystem/DaemonLockProbe.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(!text.contains("flock("), "DaemonLockProbe.swift takes a lock")
        #expect(!text.contains("O_CREAT"), "DaemonLockProbe.swift may create the lock file")
        #expect(text.contains("/proc/locks"))
    }

    @Test func theLocalSocketFileStaysLocal() throws {
        let url = Self.packageRoot.appendingPathComponent("Sources/GestoLinuxSystem/UnixDomainSocket.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("AF_UNIX"))
        for token in ["AF_INET", "AF_INET6", "getaddrinfo", "sockaddr_in"] {
            #expect(!text.contains(token), "UnixDomainSocket.swift uses \(token)")
        }
    }

    /// The umask is shared by the whole process. Changing it around `bind` once gave a child that another thread
    /// started in that moment a mask that stripped the execute bit from unpacked binaries (a flaky test), so the
    /// socket file gets its mode with `chmod` after `bind` instead.
    @Test func theSocketDoesNotTouchTheProcessUmask() throws {
        let url = Self.packageRoot.appendingPathComponent("Sources/GestoLinuxSystem/UnixDomainSocket.swift")
        let code = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
        #expect(!code.contains { $0.contains("umask(") })
        #expect(code.contains { $0.contains("chmod(path, 0o600)") })
    }

    /// The search menu reads the selection of the user (issue #230) and nothing else. Only the X11 PRIMARY selection
    /// (what is highlighted) may be read: the CLIPBOARD (what was copied) holds passwords and other private data.
    @Test func searchMenuNeverTouchesTheClipboard() throws {
        let files = try Self.sourceFiles(under: "Desktop/Sources")
        #expect(!files.isEmpty)
        for url in files {
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(!text.contains("gdk_display_get_clipboard"), "\(url.lastPathComponent) reads the clipboard")
        }
        let search = Self.packageRoot.appendingPathComponent(Self.webSearchSource)
        let source = try String(contentsOf: search, encoding: .utf8)
        #expect(source.contains("gdk_display_get_primary_clipboard"))
    }

    /// A web search opens a URL in the default browser. That is the only place in the Linux layer that may, and it
    /// refuses everything but http and https, so the search menu cannot be turned into an opener for other schemes.
    @Test func webSearchIsTheOnlyURIOpener() throws {
        let files = try Self.sourceFiles(under: "Sources") + Self.sourceFiles(under: "Desktop/Sources")
        #expect(!files.isEmpty)
        var openers: [String] = []
        for url in files {
            let text = try String(contentsOf: url, encoding: .utf8)
            if text.contains("launch_default_for_uri") { openers.append(url.path) }
        }
        #expect(openers.count == 1)
        #expect(openers.first?.hasSuffix(Self.webSearchSource) == true)
        let source = try String(contentsOf: Self.packageRoot.appendingPathComponent(Self.webSearchSource), encoding: .utf8)
        #expect(source.contains("\"https://\""))
        #expect(source.contains("\"http://\""))
        // The scheme check ignores case ("HTTPS://" is a valid URL) and the opener is called from exactly one place.
        #expect(source.contains("g_ascii_strncasecmp"))
        #expect(source.contains("g_ascii_strncasecmp(uri, \"https://\", 8)"))
        #expect(source.contains("g_ascii_strncasecmp(uri, \"http://\", 7)"))
        #expect(!source.contains("g_str_has_prefix(uri, \"http"))
        #expect(source.components(separatedBy: "g_app_info_launch_default_for_uri_async(").count == 2)
    }

    /// The search menu handles the selected text, so its sources must not print or log anything (issue #230).
    /// The dialog and modifier protections of the search menu (issue #230) live in X11 code that no unit test can
    /// reach: the fresh read before typing must be the only read that checks the window kind, and the modifier query
    /// must use the tested mask function, so a hand-written mask cannot bring back the Caps Lock or AltGr bugs.
    @Test func typingChecksRunThroughTheTestedHelpers() throws {
        let url = Self.packageRoot.appendingPathComponent("Sources/GestoLinuxSystem/X11DesktopObserver.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.components(separatedBy: "readActiveWindow(checkingWindowKind: true)").count == 2)
        #expect(source.contains("func readActiveWindowNow()"))
        #expect(source.contains("LinuxModifierMask.blocksTyping(reply.pointee.mask)"))
    }

    @Test func searchMenuSourcesDoNotLog() throws {
        let paths = ["Desktop/Sources/GestoLinuxAgent/AgentSearchMenu.swift", Self.webSearchSource]
        for path in paths {
            let text = try String(contentsOf: Self.packageRoot.appendingPathComponent(path), encoding: .utf8)
            for token in ["print(", "g_print", "g_message", "g_warning", "g_debug", "printf", "NSLog",
                          "debugPrint(", "dump(", "puts(", "fputs(", "g_log", "g_critical", "g_error", "syslog", "standardError"] {
                #expect(!text.contains(token), "\(path) uses \(token)")
            }
        }
    }
}
