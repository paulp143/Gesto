#if os(Linux)
import CGestoGtk
import Foundation

/// Developer probe for the search menu (issue #230); it is not packaged and goes away once the agent uses the C layer.
/// Every five seconds it reads the PRIMARY selection and, if there is text, shows the menu at the pointer. It prints
/// only lengths and outcomes, never the selected text.
///
/// Like the agent it runs the GLib main loop and uses no Swift concurrency: callbacks come from GLib through C
/// function pointers and carry this object as their context.
/// Writes one line straight to standard output, unbuffered, so a redirected log shows each round as it happens.
/// Each line starts with the wall-clock time (HH:mm:ss.SSS), to line it up with the `xprop -spy` log.
func say(_ line: String) {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm:ss.SSS"
    FileHandle.standardOutput.write(Data((formatter.string(from: Date()) + " " + line + "\n").utf8))
}

final class SearchProbe {
    static let roundMilliseconds: UInt32 = 5000
    private let titles = ["Google", "DuckDuckGo", "Dateien"]

    func start() {
        guard gesto_init() == 1 else {
            say("search menu: no usable display")
            exit(1)
        }
        guard gesto_search_menu_init() == 1 else {
            say("search menu: not available (no X11)")
            exit(0)
        }
        scheduleRound()
        gesto_main_loop_run()
    }

    private func scheduleRound() {
        let context = Unmanaged.passRetained(self).toOpaque()
        _ = gesto_timeout_once(
            Self.roundMilliseconds,
            { context in
                guard let context else { return }
                Unmanaged<SearchProbe>.fromOpaque(context).takeUnretainedValue().readSelection()
            },
            context,
            { context in
                if let context { Unmanaged<SearchProbe>.fromOpaque(context).release() }
            }
        )
    }

    private func readSelection() {
        say("round: reading PRIMARY")
        let context = Unmanaged.passRetained(self).toOpaque()
        gesto_primary_read(
            8192,
            300,
            { context, _, length, truncated in
                guard let context else { return }
                Unmanaged<SearchProbe>.fromOpaque(context).takeUnretainedValue().selectionRead(length: Int(length), truncated: truncated != 0)
            },
            context,
            { context in
                if let context { Unmanaged<SearchProbe>.fromOpaque(context).release() }
            }
        )
    }

    private func selectionRead(length: Int, truncated: Bool) {
        guard length > 0 else {
            say("primary: none, no menu")
            scheduleRound()
            return
        }
        say("primary: \(length) bytes, truncated=\(truncated)")
        showMenu()
    }

    private func showMenu() {
        let context = Unmanaged.passRetained(self).toOpaque()
        var pointers: [UnsafeMutablePointer<CChar>?] = titles.map { strdup($0) }
        defer { for pointer in pointers { free(pointer) } }
        let shown = pointers.withUnsafeMutableBufferPointer { buffer in
            buffer.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: buffer.count) { rebound in
                gesto_search_menu_show(
                    rebound,
                    Int32(buffer.count),
                    { context, index in
                        guard let context else { return }
                        Unmanaged<SearchProbe>.fromOpaque(context).takeUnretainedValue().choose(Int(index))
                    },
                    { context in
                        guard let context else { return }
                        Unmanaged<SearchProbe>.fromOpaque(context).takeUnretainedValue().menuClosed()
                    },
                    context,
                    { context in
                        if let context { Unmanaged<SearchProbe>.fromOpaque(context).release() }
                    }
                )
            }
        }
        if shown == 1 {
            say("menu: shown")
        } else {
            say("menu: could not be shown")
            scheduleRound()
        }
    }

    private func choose(_ index: Int) {
        switch index {
        case 0:
            say("web: launched=\(gesto_open_web_uri("https://www.google.com/search?q=gesto-probe"))")
        case 1:
            say("ftp refused: \(gesto_open_web_uri("ftp://example.com") == 0 ? "yes" : "no")")
        default:
            say("files: launched=\(gesto_open_files_window())")
        }
    }

    private func menuClosed() {
        say("menu closed")
        scheduleRound()
    }
}

SearchProbe().start()
#else
import Foundation

FileHandle.standardError.write(Data("gesto-search-probe runs on Linux only.\n".utf8))
exit(1)
#endif
