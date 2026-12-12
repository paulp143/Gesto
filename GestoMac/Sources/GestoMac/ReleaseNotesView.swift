import GestoCore
import SwiftUI

/// Content of the release notes window (issue #242). Plain text only: no Markdown, no links, no animation.
struct ReleaseNotesView: View {
    static let width: CGFloat = 520
    static let height: CGFloat = 560
    static let minimumWidth: CGFloat = 420
    static let minimumHeight: CGFloat = 320

    let sections: [ReleaseNotesSection]
    let close: @MainActor () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if sections.isEmpty {
                        Text(verbatim: ReleaseNotesPresentation.emptyText)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(sections, id: \.version) { section in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(verbatim: ReleaseNotesPresentation.sectionTitle(section.version))
                                .font(.title2.bold())
                            ForEach(section.groups, id: \.kind) { group in
                                Text(verbatim: ReleaseNotesPresentation.groupTitle(group.kind))
                                    .font(.headline)
                                ForEach(Array(group.items.enumerated()), id: \.offset) { _, item in
                                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                                        Text(verbatim: "•")
                                        Text(verbatim: item)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            }
            Divider()
            HStack {
                Spacer()
                Button(ReleaseNotesPresentation.closeTitle) {
                    close()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(minWidth: Self.minimumWidth, minHeight: Self.minimumHeight)
    }
}
