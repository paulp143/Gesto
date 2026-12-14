#if os(Linux)
import CGestoGtk
import Foundation
import GestoCore
import GestoLinuxKit

/// The release notes window in GTK (issue #243): sections as plain labels (no markup) in a scrolled list, with a
/// "Fertig"/"Done" button. Standalone for `gesto-settings --release-notes`, as a dialog from the About tab.
enum ReleaseNotesWindow {
    /// Reads and parses the packaged release notes in `language`, else those of the other language (issue #266).
    /// Every problem goes to stderr; `nil` if neither file is there or readable.
    static func load(executablePath: String, language: Language = Localization.language) -> ReleaseNotes? {
        ReleaseNotesLocalization.choose(preferred: language) { language in
            let name = ReleaseNotesLocalization.fileName(for: language)
            guard let path = LinuxPaths.releaseNotesFile(executablePath: executablePath, language: language) else { return nil }
            guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
                FileHandle.standardError.write(Data("gesto-settings: cannot read \(path)\n".utf8))
                return nil
            }
            let result = ReleaseNotesParser.parse(text, language: language)
            for issue in result.issues {
                FileHandle.standardError.write(Data("gesto-settings: \(name) \(issue)\n".utf8))
            }
            return result.notes
        }
    }

    /// The sections, each with its groups and items, in a scrolled list; the close button calls `close`.
    static func content(sections: [ReleaseNotesSection], close: @escaping () -> Void) -> Widget {
        let list = gesto_box_new(1, 12)!
        gesto_widget_set_margins(list, 20)
        if sections.isEmpty {
            gesto_box_append(list, hint(ReleaseNotesPaneModel.emptyText))
        }
        for section in sections {
            let title = gesto_label_new(ReleaseNotesPaneModel.sectionTitle(section.version))!
            gesto_widget_add_class(title, "title-2")
            gesto_box_append(list, title)
            for group in section.groups {
                gesto_box_append(list, heading(ReleaseNotesPaneModel.groupTitle(group.kind)))
                for item in group.items {
                    let label = gesto_label_new(ReleaseNotesPaneModel.itemText(item))!
                    gesto_label_set_wrap(label, 1)
                    gesto_label_set_selectable(label, 1)
                    gesto_box_append(list, label)
                }
            }
        }

        let root = gesto_box_new(1, 0)!
        gesto_box_append(root, gesto_scrolled_new(list)!)
        let actions = gesto_box_new(0, 6)!
        gesto_widget_set_margins(actions, 12)
        let done = gesto_button_new(ReleaseNotesPaneModel.closeTitle)!
        onClicked(done, close)
        gesto_box_append(actions, done)
        gesto_box_append(root, actions)
        return root
    }

    /// Modal dialog over `parent` (the About tab's settings window).
    static func presentDialog(parent: Widget, sections: [ReleaseNotesSection]) {
        let window = gesto_dialog_window_new(parent, ReleaseNotesPaneModel.windowTitle, 520, 600)!
        gesto_window_set_child(window, content(sections: sections) { gesto_window_close(window) })
        gesto_window_present(window)
    }

    /// Standalone window of the release notes process; returns the window.
    static func presentStandalone(application: Widget, sections: [ReleaseNotesSection]) -> Widget {
        let window = gesto_window_new(application, ReleaseNotesPaneModel.windowTitle, 520, 600)!
        gesto_window_set_child(window, content(sections: sections) { gesto_window_close(window) })
        gesto_window_present(window)
        return window
    }
}
#endif
