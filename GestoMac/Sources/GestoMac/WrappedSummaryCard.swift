import GestoCore
import SwiftUI

/// The last card. The same view is shown in the window and rendered into the PNG (issue #218).
struct WrappedSummaryCard: View {
    let model: WrappedModel

    var body: some View {
        let report = model.report
        WrappedCardFrame(card: .summary, year: report.period.year) {
            VStack(alignment: .leading, spacing: 28) {
                Text(WrappedPresentation.eyebrow)
                    .font(.system(size: 22, weight: .medium))
                    .tracking(4)
                    .foregroundStyle(WrappedStyle.eyebrow)
                Text("Summary")
                    .font(.system(size: 64, weight: .semibold))

                row(label: "Total gestures", value: WrappedPresentation.count(report.totalGestures), background: WrappedStyle.rowStrong)

                Text("TOP GESTURES")
                    .font(.system(size: 22, weight: .medium))
                    .tracking(4)
                    .foregroundStyle(WrappedStyle.eyebrow)
                    .padding(.top, 8)

                let backgrounds = [WrappedStyle.rowStrong, WrappedStyle.rowMedium, WrappedStyle.rowSoft]
                ForEach(Array(report.topGestures.prefix(3).enumerated()), id: \.offset) { index, usage in
                    gestureRow(index: index, usage: usage, background: backgrounds[index])
                }
            }
        }
    }

    private func row(label: String, value: String, background: Color) -> some View {
        HStack {
            Text(label).font(.system(size: 30))
            Spacer()
            Text(value).font(.system(size: 36, weight: .bold, design: .rounded))
        }
        .padding(24)
        .background(background, in: RoundedRectangle(cornerRadius: 24))
    }

    private func gestureRow(index: Int, usage: GestureUsage, background: Color) -> some View {
        HStack(spacing: 20) {
            Text(String(format: "%02d", index + 1))
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(WrappedStyle.eyebrow)
            Text(usage.gesture.description)
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(WrappedStyle.accent)
                .accessibilityLabel(WrappedPresentation.gestureWords(usage.gesture))
            Text(model.actionTitle(usage.mainAction))
                .font(.system(size: 30, weight: .semibold))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Text(WrappedPresentation.count(usage.count))
                .font(.system(size: 30, weight: .bold, design: .rounded))
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 22)
        .background(background, in: RoundedRectangle(cornerRadius: 24))
    }
}
