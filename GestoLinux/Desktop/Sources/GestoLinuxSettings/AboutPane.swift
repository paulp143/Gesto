#if os(Linux)
import CGestoGtk
import Foundation
import GestoCore
import GestoLinuxKit

/// The "Über Gesto" tab (issue #235): name and version, the three GitHub buttons side by side (bug, private
/// security report, star) and a short privacy statement with the exceptions in one compact paragraph. The
/// link buttons hand the address to the desktop's browser; this process makes no request.
final class AboutPane {
    let root: Widget

    init(executablePath: String, showReleaseNotes: @escaping () -> Void) {
        // Scrollable: the tallest page sets the smallest height of the window, which would not fit a small screen.
        let content = gesto_box_new(1, 16)!
        root = gesto_scrolled_new(content)!
        gesto_widget_set_margins(content, 24)

        let title = gesto_label_new(AboutPaneModel.appName)!
        gesto_widget_add_class(title, "title-1")
        gesto_box_append(content, title)
        let rawVersion = LinuxPaths.versionFile(executablePath: executablePath)
            .flatMap { try? String(contentsOfFile: $0, encoding: .utf8) }
        let versionLabel = gesto_label_new(AboutPaneModel.versionText(fileText: rawVersion))!
        gesto_label_set_selectable(versionLabel, 1)
        gesto_widget_add_class(versionLabel, "dim-label")
        gesto_box_append(content, versionLabel)

        let releaseNotesRow = gesto_box_new(0, 12)!
        let releaseNotesButton = gesto_button_new(ReleaseNotesPaneModel.buttonTitle)!
        onClicked(releaseNotesButton, showReleaseNotes)
        gesto_box_append(releaseNotesRow, releaseNotesButton)
        gesto_box_append(content, releaseNotesRow)

        let buttons = gesto_box_new(0, 12)!
        gesto_box_append(buttons, gesto_link_button_new(ProjectLinks.bugReportAddress, AboutPaneModel.reportBugTitle)!)
        gesto_box_append(buttons, gesto_link_button_new(ProjectLinks.securityReportAddress, AboutPaneModel.reportSecurityTitle)!)
        gesto_box_append(buttons, gesto_link_button_new(ProjectLinks.repositoryAddress, AboutPaneModel.starTitle)!)
        gesto_box_append(content, buttons)

        gesto_box_append(content, heading(AboutPaneModel.privacyTitle))
        let privacy = gesto_label_new(AboutPaneModel.privacyText)!
        gesto_label_set_wrap(privacy, 1)
        gesto_box_append(content, privacy)
        gesto_box_append(content, hint(AboutPaneModel.detailsText))
    }
}
#endif
