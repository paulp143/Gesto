#if os(Linux)
import CGestoGtk
import Foundation
import Glibc
import GestoCore
import GestoLinuxKit

/// `gesto-settings --release-notes …` (issue #243): a short-lived process that shows the release notes window and
/// ends when the window closes, so its memory goes back to the system. With no notes to show it exits before any GTK
/// initialisation.
final class ReleaseNotesApp {
    private let selection: ReleaseNotesSelection
    private let executablePath: String
    private var sections: [ReleaseNotesSection] = []

    init(selection: ReleaseNotesSelection, executablePath: String) {
        self.selection = selection
        self.executablePath = executablePath
    }

    func run() -> Never {
        sections = ReleaseNotesWindow.load(executablePath: executablePath)?.sections(for: selection) ?? []
        if sections.isEmpty {
            FileHandle.standardError.write(Data("gesto-settings: no release notes to show\n".utf8))
            exit(0)
        }
        // Software rendering, like the other GTK processes of Gesto.
        setenv("GSK_RENDERER", "cairo", 0)
        // Same WM_CLASS as the settings window, so the help bar keeps away from it.
        gesto_set_program_name(LinuxAppIdentity.settingsAppIdentifier)
        guard let application = gesto_application_new("com.gesto.ReleaseNotes") else { exit(1) }
        let context = Unmanaged.passRetained(self).toOpaque()
        gesto_signal_connect(application, "activate", { context in
            guard let context else { return }
            let app = Unmanaged<ReleaseNotesApp>.fromOpaque(context).takeUnretainedValue()
            app.activate(application: app.applicationWidget)
        }, context, { context in
            if let context { Unmanaged<ReleaseNotesApp>.fromOpaque(context).release() }
        })
        applicationWidget = application
        exit(gesto_application_run(application))
    }

    private var applicationWidget: Widget?

    private func activate(application: Widget?) {
        guard let application else { return }
        _ = ReleaseNotesWindow.presentStandalone(application: application, sections: sections)
    }
}
#endif
