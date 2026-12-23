#if os(Linux)
import CGestoGtk
import Foundation
import Glibc
import GestoAgentProtocol
import GestoLinuxKit
import GestoLinuxSystem

/// Entry point of `gesto-agent`. Called from the top-level code, which is isolated to the main actor in
/// Swift 6; everything below is plain synchronous code on the GTK main thread.
enum AgentMain {
    static func run(arguments: [String]) -> Never {
        LinuxLanguage.configure(environment: ProcessInfo.processInfo.environment)
        let app = AgentApp()
        app.start()
        gesto_main_loop_run()
        app.stop()
        exit(0)
    }
}

/// The resident GTK process next to the daemon (issue #172): draws the HUD and the help bar and shows
/// the tray icon and the notifications. It talks to the daemon over its standard input, a socket the
/// daemon created; when the daemon ends, the agent reads end-of-file and ends too.
///
/// The update work does not run here: `AgentUpdateHub` starts the short-lived `gesto-update` helper on demand and
/// serves its status over a private socket (issue #207), so the agent itself never touches the network.
///
/// No Swift concurrency here: GTK runs the GLib main loop on the main thread, so the Dispatch main queue
/// is never drained and any hop to it would silently never run. Callbacks come from GLib through C
/// function pointers; the context is this object, retained once for the lifetime of the watch.
final class AgentApp {
    private var splitter = LineSplitter()
    private var readBuffer = [UInt8](repeating: 0, count: 4096)
    /// Draws the HUD, the help bar and the trail from the daemon's messages (issue #177).
    private var overlay = AgentOverlay(canDrawOverlay: false, canDrawTrail: false)
    /// The last pause state of the tray; a problem asks for attention without saying whether gestures are paused.
    private var isPaused = false
    /// Serves the update status and runs the update helper (issue #207).
    private var updateHub: AgentUpdateHub?
    /// The search menu (issue #230); unavailable until `start` knows whether X11 is in use.
    private var searchMenu = AgentSearchMenu(isAvailable: false, send: { _ in }, hint: { _ in })
    /// The function menu (issue #318); unavailable until `start` knows whether X11 is in use.
    private var functionMenu = AgentFunctionMenu(isAvailable: false, send: { _ in })
    /// The page of the browser (issue #336). Holds nothing, and opens no connection, until the daemon asks.
    private lazy var pageWatch = AgentPageWatch(send: { [unowned self] in send($0) })

    func start() {
        guard gesto_init() == 1 else {
            Self.say("gesto-agent: no usable display; the tray, HUD and notifications are off")
            exit(1)
        }
        let canDrawOverlay = gesto_overlay_init() == 1
        // The trail needs the overlay (X11) and a 32-bit visual with XShape.
        let canDrawTrail = canDrawOverlay && gesto_trail_init() == 1
        overlay = AgentOverlay(canDrawOverlay: canDrawOverlay, canDrawTrail: canDrawTrail)
        let canShowSearchMenu = canDrawOverlay && gesto_search_menu_init() == 1
        if canDrawOverlay, !canShowSearchMenu {
            Self.say("gesto-agent: search menu unavailable: no X11 anchor window")
        }
        functionMenu = AgentFunctionMenu(isAvailable: canShowSearchMenu, send: { [unowned self] in send($0) })
        searchMenu = AgentSearchMenu(
            isAvailable: canShowSearchMenu,
            send: { [unowned self] in send($0) },
            hint: { [unowned self] text in
                overlay.handle(.hudText(text, milliseconds: LinuxSearchMenu.hintMilliseconds))
            }
        )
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
        startUpdateHub()
        send(.ready(hud: canDrawOverlay, trail: canDrawTrail))
    }

    /// The hub stays quiet until the daemon says that the setting is on: no helper, no network.
    private func startUpdateHub() {
        let executable = Self.executablePath()
        let hub = AgentUpdateHub(
            helperPath: LinuxPaths.sibling("gesto-update", ofExecutable: executable),
            socketPath: LinuxPaths.updateSocket(environment: ProcessInfo.processInfo.environment),
            setTray: { label in gesto_tray_set_update(label) },
            requestQuit: { [unowned self] in send(.quit) }
        )
        hub.start()
        updateHub = hub
    }

    /// Ends what the agent started; called when the main loop is over.
    func stop() {
        updateHub?.stop()
        pageWatch.stop()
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
        gesto_tray_set_texts(
            TrayTexts.settings, TrayTexts.pauseGestures, TrayTexts.resumeGestures, TrayTexts.quit,
            TrayTexts.tooltipActive, TrayTexts.tooltipPaused
        )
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
        case .strokeBegin:
            // A new gesture closes an open search menu.
            searchMenu.close()
            overlay.handle(message)
        case .hudShow, .hudUpdate, .hudHide, .hudText, .helpBar, .helpBarHide,
             .trailPoint, .overlayStyle, .trailEffects:
            overlay.handle(message)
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
        case .updateSetting(let enabled):
            updateHub?.settingChanged(isEnabled: enabled)
        case .searchMenuOpen(let items):
            searchMenu.open(items)
        case .searchMenuClose:
            searchMenu.close()
        case .launchFiles:
            searchMenu.launchFiles()
        case .functionMenuOpen(let id, let items):
            functionMenu.open(id: id, items: items)
        case .functionMenuClose:
            functionMenu.close()
        case .pageWatch(let enabled, let number):
            pageWatch.watch(enabled, number: number)
        case .pageRecheck(let number):
            pageWatch.watch(true, number: number, isRecheck: true)
        }
    }

    // MARK: Messages to the daemon

    /// A write that stopped halfway left a broken line in the socket; the next message starts with a newline so the
    /// daemon drops that line instead of gluing it to the next one.
    private var needsLineBreak = false

    /// Written to the same socket. `false` if the line did not go in whole (the socket is full, or the daemon is
    /// gone and the agent ends with it); a message that matters is then owed again by its sender.
    @discardableResult
    private func send(_ message: AgentToDaemon) -> Bool {
        var bytes = Array(AgentWireFormat.encode(message).utf8)
        if needsLineBreak { bytes.insert(0x0A, at: 0) }
        let written = bytes.withUnsafeBytes { Glibc.send(0, $0.baseAddress, $0.count, Int32(MSG_NOSIGNAL)) }
        if written == bytes.count {
            needsLineBreak = false
            return true
        }
        if written > 0 { needsLineBreak = true }
        return false
    }

    /// Path of the running executable; `gesto-update` is found next to it.
    private static func executablePath() -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX) + 1)
        let length = readlink("/proc/self/exe", &buffer, buffer.count - 1)
        guard length > 0 else { return CommandLine.arguments[0] }
        return String(decoding: buffer[0..<length].map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    private static func say(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}
#endif
