#if os(Linux)
import CGestoGtk
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit
import GestoLinuxSystem

/// Entry point of `gesto-settings`. Called from the top-level code, which is isolated to the main actor
/// in Swift 6; everything below is plain synchronous code on the GTK main thread.
enum SettingsMain {
    static func run() -> Never {
        LinuxLanguage.configure(environment: ProcessInfo.processInfo.environment)
        switch LinuxReleaseNotesLaunch.mode(arguments: Array(CommandLine.arguments.dropFirst())) {
        case let .releaseNotes(selection):
            ReleaseNotesApp(selection: selection, executablePath: executablePath()).run()
        case .invalid:
            FileHandle.standardError.write(Data("gesto-settings: invalid --release-notes arguments\n".utf8))
            exit(2)
        case .settings:
            break
        }
        let environment = ProcessInfo.processInfo.environment
        guard let directory = LinuxPaths.configDirectory(environment: environment) else {
            FileHandle.standardError.write(Data("gesto-settings: neither XDG_CONFIG_HOME nor HOME is an absolute path\n".utf8))
            exit(1)
        }
        SettingsApp(directory: directory, environment: environment).run()
    }

    /// Path of the running executable; the data folder is found relative to it.
    static func executablePath() -> String {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX) + 1)
        let length = readlink("/proc/self/exe", &buffer, buffer.count - 1)
        guard length > 0 else { return CommandLine.arguments[0] }
        return String(decoding: buffer[0..<length].map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}

/// The settings window (issue #172). One window per process: GtkApplication makes the second start of
/// `gesto-settings` bring the open window to the front instead of opening another one.
///
/// No Swift concurrency: GTK runs the GLib main loop on the main thread, so the Dispatch main queue is
/// never drained there.
final class SettingsApp {
    private let directory: String
    private let environment: [String: String]
    /// The language preference this run started with, read before the user can change it (issue #262).
    private let launchLanguage: LanguagePreference
    private var application: Widget?
    private var window: Widget?
    private var controller: SettingsController?
    private var generalPane: GeneralPane?
    private var gesturesPane: GesturesPane?
    private var appsPane: AppsPane?
    private var searchMenuPane: SearchMenuPane?
    private var sitesPane: SitesPane?
    private var appearancePane: AppearancePane?
    private var aboutPane: AboutPane?

    init(directory: String, environment: [String: String]) {
        self.directory = directory
        self.environment = environment
        launchLanguage = LanguagePreference.stored(
            inSettingsData: LinuxLanguage.settingsFile(environment: environment).flatMap { FileManager.default.contents(atPath: $0) }
        )
    }

    func run() -> Never {
        // Software rendering, like the agent: no GL or Vulkan driver is loaded for a window of switches.
        setenv("GSK_RENDERER", "cairo", 0)
        // Before the application exists: the program name becomes the window class (WM_CLASS), which the
        // help bar uses to stay away from this window.
        gesto_set_program_name(LinuxAppIdentity.settingsAppIdentifier)
        guard let application = gesto_application_new("com.gesto.Settings") else { exit(1) }
        self.application = application
        let context = Unmanaged.passRetained(self).toOpaque()
        gesto_signal_connect(application, "activate", { context in
            guard let context else { return }
            Unmanaged<SettingsApp>.fromOpaque(context).takeUnretainedValue().activate()
        }, context, { context in
            if let context { Unmanaged<SettingsApp>.fromOpaque(context).release() }
        })
        exit(gesto_application_run(application))
    }

    /// "Neuerungen" in the About tab: the whole history in a dialog over the settings window (issue #243).
    private func showReleaseNotes() {
        guard let window else { return }
        let sections = ReleaseNotesWindow.load(executablePath: SettingsMain.executablePath())?.sections(for: .all) ?? []
        ReleaseNotesWindow.presentDialog(parent: window, sections: sections)
    }

    private func activate() {
        if let window {
            gesto_window_present(window)
            return
        }
        let controller = SettingsController(directory: directory)
        self.controller = controller
        let general = GeneralPane(
            controller: controller, environment: environment, executablePath: SettingsMain.executablePath(),
            launchLanguage: launchLanguage
        )
        generalPane = general
        let appearance = AppearancePane(controller: controller, session: LinuxSession(environment: environment))
        appearancePane = appearance

        let gestures = GesturesPane(controller: controller)
        gesturesPane = gestures
        let apps = AppsPane(
            controller: controller,
            userProfilesDirectory: LinuxPaths.userProfilesDirectory(environment: environment),
            dataDirectory: LinuxPaths.dataDirectory(environment: environment, executablePath: SettingsMain.executablePath())
        )
        appsPane = apps
        // `SitesPaneModel.isTabVisible` alone decides whether the tab is built and shown (issue #336).
        let sites = SitesPaneModel.isTabVisible ? SitesPane(controller: controller, environment: environment) : nil
        sitesPane = sites
        let searchMenu = SearchMenuPane(controller: controller)
        searchMenuPane = searchMenu
        let about = AboutPane(executablePath: SettingsMain.executablePath(), showReleaseNotes: { [weak self] in
            self?.showReleaseNotes()
        })
        aboutPane = about

        // Tabs in this order; the window opens on "Allgemein" while the input rights are missing.
        let notebook = gesto_notebook_new()!
        gesto_notebook_insert(notebook, gestures.root, Localization.text(de: "Gesten", en: "Gestures"), -1)
        gesto_notebook_insert(notebook, apps.root, "Apps", -1)
        if let sites { gesto_notebook_insert(notebook, sites.root, SitesPaneModel.tabTitle, -1) }
        gesto_notebook_insert(notebook, searchMenu.root, SearchMenuPaneModel.tabTitle, -1)
        gesto_notebook_insert(notebook, appearance.root, Localization.text(de: "Darstellung", en: "Appearance"), -1)
        let generalIndex: Int32 = sites == nil ? 4 : 5
        gesto_notebook_insert(notebook, general.root, Localization.text(de: "Allgemein", en: "General"), -1)
        // Last, so generalIndex stays the position of "Allgemein".
        gesto_notebook_insert(notebook, about.root, AboutPaneModel.tabTitle, -1)
        let window = gesto_window_new(application, Localization.text(de: "Gesto Einstellungen", en: "Gesto Settings"), 600, 680)!
        gesto_window_set_child(window, notebook)
        gestures.parentWindow = window
        searchMenu.parentWindow = window
        sites?.parentWindow = window
        self.window = window
        // The daemon status row (issue #252) is refreshed whenever the settings window gains focus.
        onWindowActiveChanged(window) { [unowned general] isActive in
            if isActive { general.refreshDaemonStatus() }
        }
        if general.needsAttention { gesto_notebook_select(notebook, generalIndex) }
        // An update that is found while the window is open brings its tab to the front.
        general.updateSection.onUpdateFound = { gesto_notebook_select(notebook, generalIndex) }
        // A downloaded update waits for the user's answer: its tab comes to the front, with the dialog on top.
        general.updateSection.onConfirmationNeeded = { gesto_notebook_select(notebook, generalIndex) }
        general.updateSection.parentWindow = window
        if let gnome = general.gnomeSection {
            gnome.onStateChange = { [unowned general, unowned appearance] state in
                general.gnomeStateChanged(state)
                appearance.gnomeStateChanged(state)
            }
            // A question that is still running when the window closes is dropped.
            gesto_signal_connect(window, "destroy", { _ in gesto_shell_query_cancel() }, nil, nil)
            gnome.refresh()
        }
        gesto_window_present(window)
    }
}
#endif
