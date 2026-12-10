#if os(Linux)
import CGestoGtk
import Foundation
import GestoCore
import GestoLinuxKit

/// The "Über Gesto" tab (issue #235): version, the two links and the privacy text. The link buttons hand the
/// address to the desktop's browser; this process makes no request.
final class AboutPane {
    let root: Widget

    init(executablePath: String) {
        root = gesto_box_new(1, 12)
        gesto_widget_set_margins(root, 16)

        gesto_box_append(root, heading(AboutPaneModel.appName))
        let rawVersion = LinuxPaths.versionFile(executablePath: executablePath)
            .flatMap { try? String(contentsOfFile: $0, encoding: .utf8) }
        let versionLabel = gesto_label_new(AboutPaneModel.versionText(fileText: rawVersion))!
        gesto_label_set_selectable(versionLabel, 1)
        gesto_box_append(root, versionLabel)

        gesto_box_append(root, heading(AboutPaneModel.feedbackTitle))
        gesto_box_append(root, gesto_link_button_new(ProjectLinks.bugReportAddress, AboutPaneModel.reportBugTitle)!)
        gesto_box_append(root, hint(AboutPaneModel.reportBugHint))
        gesto_box_append(root, gesto_link_button_new(ProjectLinks.repositoryAddress, AboutPaneModel.starTitle)!)
        gesto_box_append(root, hint(AboutPaneModel.starHint))
        gesto_box_append(root, hint(AboutPaneModel.linksHint))

        gesto_box_append(root, heading(AboutPaneModel.privacyTitle))
        gesto_box_append(root, hint(AboutPaneModel.privacyText))
        gesto_box_append(root, hint(AboutPaneModel.updateExceptionText))
        gesto_box_append(root, hint(AboutPaneModel.searchMenuText))
        gesto_box_append(root, hint(AboutPaneModel.statisticsText))
    }
}
#endif
