#if os(Linux)
import CGestoGtk
import Foundation
import Glibc
import GestoAgentProtocol

/// Entry point of `gesto-agent`. Called from the top-level code, which is isolated to the main actor in
/// Swift 6; everything below is plain synchronous code on the GTK main thread.
enum AgentMain {
    static func run(arguments: [String]) -> Never {
        let app = AgentApp()
        app.start()
        gesto_main_loop_run()
        exit(0)
    }
}

/// The resident GTK process next to the daemon (issue #172): draws the HUD and the help bar and shows
/// the tray icon and the notifications. It talks to the daemon over its standard input, a socket the
/// daemon created; when the daemon ends, the agent reads end-of-file and ends too.
///
/// No Swift concurrency here: GTK runs the GLib main loop on the main thread, so the Dispatch main queue
/// is never drained and any hop to it would silently never run. Callbacks come from GLib through C
/// function pointers; the context is this object, retained once for the lifetime of the watch.
final class AgentApp {
    private var splitter = LineSplitter()
    private var readBuffer = [UInt8](repeating: 0, count: 4096)
    /// `true` on X11, where the overlay windows exist.
    private var canDrawOverlay = false
    /// The last pause state of the tray; a problem asks for attention without saying whether gestures are paused.
    private var isPaused = false

    func start() {
        guard gesto_init() == 1 else {
            Self.say("gesto-agent: no usable display; the tray, HUD and notifications are off")
            exit(1)
        }
        canDrawOverlay = gesto_overlay_init() == 1
        // The daemon's end is non-blocking; reading must never stall the GTK loop.
        _ = fcntl(0, F_SETFL, fcntl(0, F_GETFL) | O_NONBLOCK)
        let context = Unmanaged.passRetained(self).toOpaque()
        _ = gesto_watch_fd(
            0,
            { context, value in
                guard let context else { return }
                let app = Unmanaged<AgentApp>.fromOpaque(context).takeUnretainedValue()
                if value == 1 {
                    app.readAvailable()
                } else {
                    gesto_main_loop_quit()
                }
            },
            context,
            { context in
                if let context { Unmanaged<AgentApp>.fromOpaque(context).release() }
            }
        )
        startTray(context: context)
        send(.ready(hud: canDrawOverlay, trail: false))
    }

    /// The icon asks the agent, not the daemon, to react to clicks: they become messages to the daemon.
    /// The context is this object, which the file descriptor watch keeps alive for the whole run.
    private func startTray(context: UnsafeMutableRawPointer) {
        var callbacks = gesto_tray_callbacks()
        callbacks.context = context
        callbacks.open_settings = { context in
            guard let context else { return }
            Unmanaged<AgentApp>.fromOpaque(context).takeUnretainedValue().send(.openSettings)
        }
        callbacks.toggle_pause = { context in
            guard let context else { return }
            Unmanaged<AgentApp>.fromOpaque(context).takeUnretainedValue().send(.togglePause)
        }
        callbacks.quit = { context in
            guard let context else { return }
            Unmanaged<AgentApp>.fromOpaque(context).takeUnretainedValue().send(.quit)
        }
        if gesto_tray_start(&callbacks) == 0 {
            // The icon still appears once a host starts; until then the notifications are all there is.
            Self.say("gesto-agent: no tray host yet; on GNOME enable the AppIndicator extension")
        }
    }

    // MARK: Messages from the daemon

    private func readAvailable() {
        while true {
            let count = readBuffer.withUnsafeMutableBytes { Glibc.read(0, $0.baseAddress, $0.count) }
            if count > 0 {
                let lines = readBuffer.withUnsafeBytes { splitter.append(UnsafeRawBufferPointer(rebasing: $0.prefix(count))) }
                for line in lines {
                    // A damaged line is dropped; the daemon's next message is a whole one again.
                    if let message = AgentWireFormat.decodeDaemonMessage(line) { handle(message) }
                }
            } else if count == 0 {
                gesto_main_loop_quit()
                return
            } else if errno == EINTR {
                continue
            } else {
                if errno != EAGAIN && errno != EWOULDBLOCK { gesto_main_loop_quit() }
                return
            }
        }
    }

    func handle(_ message: DaemonToAgent) {
        switch message {
        case .hudShow:
            if canDrawOverlay { gesto_hud_show() }
        case .hudUpdate(let arrows, let label):
            if canDrawOverlay { gesto_hud_update(arrows, label) }
        case .hudHide:
            if canDrawOverlay { gesto_hud_hide() }
        case .hudText(let text, let milliseconds):
            if canDrawOverlay { gesto_hud_text(text, UInt32(clamping: milliseconds)) }
        case .helpBar(let title, let rows, let seconds):
            if canDrawOverlay { showHelpBar(title: title, rows: rows, seconds: seconds) }
        case .helpBarHide:
            if canDrawOverlay { gesto_help_bar_hide() }
        case .tray(let state):
            switch state {
            case .running:
                isPaused = false
                gesto_tray_set_state(0, nil)
            case .paused:
                isPaused = true
                gesto_tray_set_state(1, nil)
            case .attention(let text):
                gesto_tray_set_state(isPaused ? 1 : 0, text)
            }
        case .problem(let title, let body):
            gesto_notify(title, body)
        case .strokeBegin, .trailPoint, .overlayStyle:
            // Issue #177: the daemon already sends them; AgentOverlay (a later step) turns them into drawing.
            break
        }
    }

    private func showHelpBar(title: String, rows: [HelpBarRow], seconds: Int) {
        let arrows: [UnsafeMutablePointer<CChar>?] = rows.map { strdup($0.arrows) }
        let labels: [UnsafeMutablePointer<CChar>?] = rows.map { strdup($0.label) }
        defer {
            arrows.forEach { free($0) }
            labels.forEach { free($0) }
        }
        let arrowPointers: [UnsafePointer<CChar>?] = arrows.map { $0.map { UnsafePointer($0) } }
        let labelPointers: [UnsafePointer<CChar>?] = labels.map { $0.map { UnsafePointer($0) } }
        gesto_help_bar_show(title, arrowPointers, labelPointers, Int32(rows.count), UInt32(clamping: seconds))
    }

    // MARK: Messages to the daemon

    /// Written to the same socket; failures are ignored (the daemon is gone and the agent ends with it).
    private func send(_ message: AgentToDaemon) {
        let bytes = Array(AgentWireFormat.encode(message).utf8)
        _ = bytes.withUnsafeBytes { Glibc.send(0, $0.baseAddress, $0.count, Int32(MSG_NOSIGNAL)) }
    }

    private static func say(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}
#endif
