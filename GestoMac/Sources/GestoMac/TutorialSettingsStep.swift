import SwiftUI

/// Practice area of the settings step (issue #102): one row per tab and a button that only
/// opens the settings window. Changes no setting. Layout only, no animation, no timer.
struct TutorialSettingsStepView: View {
    let openSettings: @MainActor () -> Void

    /// Fixed height of one tour row: title plus up to two lines of text.
    static let rowHeight: CGFloat = 56
    /// Fixed height of the open-settings button.
    static let buttonHeight: CGFloat = 32

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(TutorialPresentation.settingsTour, id: \.tab) { entry in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: entry.tab.systemImage)
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.tab.title)
                            .font(.headline)
                        Text(entry.text)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .frame(height: Self.rowHeight, alignment: .top)
                .accessibilityElement(children: .combine)
            }
            Button {
                openSettings()
            } label: {
                Label(TutorialPresentation.openSettingsTitle, systemImage: TutorialPresentation.systemImage(for: .settings))
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .frame(height: Self.buttonHeight)
        }
        .padding(.horizontal, 8)
    }
}
