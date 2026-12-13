import GestoCore
import SwiftUI

/// Any card of the Wrapped: the eight content cards here, the summary in `WrappedSummaryCard`.
/// The window and the PNG export both render through this view.
struct WrappedCardView: View {
    let card: WrappedCard
    let model: WrappedModel

    var body: some View {
        switch card {
        case .total: TotalCardView(model: model)
        case .timeSaved: TimeSavedCardView(model: model)
        case .topGestures: TopGesturesCardView(model: model)
        case .topApps: TopAppsCardView(model: model)
        case .activeDay: ActiveDayCardView(model: model)
        case .months: MonthsCardView(model: model)
        case .title: TitleCardView(model: model)
        case .tips: TipsCardView(model: model)
        case .summary: WrappedSummaryCard(model: model)
        }
    }
}

// MARK: - Shared pieces

/// Small caps label above a card's heading.
private struct Eyebrow: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 22, weight: .medium))
            .tracking(4)
            .foregroundStyle(WrappedStyle.eyebrow)
    }
}

/// A thin track with a filled part, `share` between 0 and 1.
private struct ShareBar: View {
    let share: Double

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(WrappedStyle.line).frame(height: 6)
            Capsule().fill(WrappedStyle.accent)
                .frame(width: 440 * min(max(share, 0), 1), height: 6)
        }
        .frame(width: 440, alignment: .leading)
    }
}

// MARK: - Card 1: total

private struct TotalCardView: View {
    let model: WrappedModel

    var body: some View {
        let report = model.report
        WrappedCardFrame(card: .total, year: report.period.year) {
            VStack(alignment: .leading, spacing: 24) {
                Eyebrow(text: WrappedPresentation.eyebrow)
                Text(verbatim: "Gestures in \(report.period.year)")
                    .font(.system(size: 56, weight: .semibold))
                Spacer()
                Text(WrappedPresentation.count(report.totalGestures))
                    .font(.system(size: 112, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                ShareBar(share: 1)
                Text(WrappedPresentation.perDay(report.averagePerDay))
                    .font(.system(size: 36))
                    .foregroundStyle(WrappedStyle.secondary)
                Spacer()
            }
        }
    }
}

// MARK: - Card 2: time saved

private struct TimeSavedCardView: View {
    let model: WrappedModel

    var body: some View {
        let report = model.report
        WrappedCardFrame(card: .timeSaved, year: report.period.year) {
            VStack(alignment: .leading, spacing: 24) {
                Eyebrow(text: WrappedPresentation.eyebrow)
                Text("Time saved")
                    .font(.system(size: 56, weight: .semibold))
                Spacer()
                Text(WrappedPresentation.timeSaved(seconds: report.timeSavedSeconds))
                    .font(.system(size: 96, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(verbatim: "\(WrappedReport.secondsSavedPerGesture) seconds per gesture")
                    .font(.system(size: 36))
                    .foregroundStyle(WrappedStyle.secondary)
                Spacer()
            }
        }
    }
}

// MARK: - Card 3: top gestures

private struct TopGesturesCardView: View {
    let model: WrappedModel

    var body: some View {
        let report = model.report
        WrappedCardFrame(card: .topGestures, year: report.period.year) {
            VStack(alignment: .leading, spacing: 22) {
                Text("Your top gestures")
                    .font(.system(size: 52, weight: .semibold))
                ForEach(Array(report.topGestures.enumerated()), id: \.offset) { index, usage in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 16) {
                            Text(String(format: "%02d", index + 1))
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .foregroundStyle(WrappedStyle.eyebrow)
                            Text(usage.gesture.description)
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(WrappedStyle.accent)
                                .accessibilityLabel(WrappedPresentation.gestureWords(usage.gesture))
                            Spacer()
                            Text(WrappedPresentation.count(usage.count))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                            Text(WrappedPresentation.percent(usage.share))
                                .font(.system(size: 24))
                                .foregroundStyle(WrappedStyle.secondary)
                                .frame(width: 70, alignment: .trailing)
                        }
                        // The name gets the full width and may wrap, so it is never cut off.
                        Text(model.actionTitle(usage.mainAction))
                            .font(.system(size: 28, weight: .semibold))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        ShareBar(share: usage.share)
                    }
                }
                Spacer()
            }
        }
    }
}

// MARK: - Card 4: top apps

private struct TopAppsCardView: View {
    let model: WrappedModel

    var body: some View {
        let report = model.report
        WrappedCardFrame(card: .topApps, year: report.period.year) {
            VStack(alignment: .leading, spacing: 26) {
                Text("Where you gestured most")
                    .font(.system(size: 52, weight: .semibold))
                if report.topApps.isEmpty {
                    Text(WrappedPresentation.noValue)
                        .font(.system(size: 36))
                        .foregroundStyle(WrappedStyle.secondary)
                }
                ForEach(Array(report.topApps.enumerated()), id: \.offset) { _, app in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(model.appName(app.bundleIdentifier))
                                .font(.system(size: 34, weight: .semibold))
                                .lineLimit(1)
                            Spacer()
                            Text(WrappedPresentation.percent(app.share))
                                .font(.system(size: 34, weight: .bold, design: .rounded))
                                .foregroundStyle(WrappedStyle.accent)
                        }
                        ShareBar(share: app.share)
                    }
                }
                Spacer()
            }
        }
    }
}

// MARK: - Card 5: most active day

private struct ActiveDayCardView: View {
    let model: WrappedModel

    var body: some View {
        let report = model.report
        WrappedCardFrame(card: .activeDay, year: report.period.year) {
            VStack(alignment: .leading, spacing: 24) {
                Eyebrow(text: WrappedPresentation.eyebrow)
                Text("Most active day")
                    .font(.system(size: 56, weight: .semibold))
                Spacer()
                Text(report.mostActiveDay.map { WrappedPresentation.dayText($0.day) } ?? WrappedPresentation.noValue)
                    .font(.system(size: 96, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if let day = report.mostActiveDay {
                    Text("\(WrappedPresentation.count(day.count)) gestures")
                        .font(.system(size: 36))
                        .foregroundStyle(WrappedStyle.secondary)
                }
                Spacer()
                if let streak = report.longestStreak {
                    Label(String("Longest streak: \(streak.length) days"), systemImage: "flame.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(WrappedStyle.accent)
                }
            }
        }
    }
}

// MARK: - Card 6: months

private struct MonthsCardView: View {
    let model: WrappedModel

    var body: some View {
        let report = model.report
        WrappedCardFrame(card: .months, year: report.period.year) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Month by month, January to November")
                    .font(.system(size: 42, weight: .semibold))
                    .padding(.bottom, 10)
                HStack {
                    column("Month", width: 90)
                    column("Total", width: 120)
                    column("Top gesture", width: 170)
                    Spacer()
                    column("Change", width: 130, alignment: .trailing)
                }
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(WrappedStyle.eyebrow)
                ForEach(Array(report.months.enumerated()), id: \.offset) { index, month in
                    HStack {
                        column(String(WrappedPresentation.monthName(month.month).prefix(3)), width: 90, bold: true)
                        column(month.total == 0 ? WrappedPresentation.noValue : WrappedPresentation.count(month.total), width: 120)
                        column(topGestureText(month), width: 170)
                        Spacer()
                        column(WrappedPresentation.monthChange(month, isFirst: index == 0), width: 130, alignment: .trailing)
                    }
                    .font(.system(size: 26))
                }
                Spacer()
                Text("\(WrappedPresentation.noValue) no gestures that month")
                    .font(.system(size: 20))
                    .foregroundStyle(WrappedStyle.secondary)
            }
        }
    }

    private func topGestureText(_ month: MonthUsage) -> String {
        guard let top = month.topGesture else { return WrappedPresentation.noValue }
        return "\(top.gesture.description) \(model.actionTitle(top.mainAction))"
    }

    private func column(_ text: String, width: CGFloat, alignment: Alignment = .leading, bold: Bool = false) -> some View {
        Text(text)
            .fontWeight(bold ? .bold : .regular)
            .lineLimit(1)
            .frame(width: width, alignment: alignment)
    }
}

// MARK: - Card 7: title

private struct TitleCardView: View {
    let model: WrappedModel

    var body: some View {
        let title = model.report.title
        WrappedCardFrame(card: .title, year: model.report.period.year) {
            VStack(alignment: .leading, spacing: 30) {
                Eyebrow(text: WrappedPresentation.eyebrow)
                Text(WrappedPresentation.titleCardTitle)
                    .font(.system(size: 52, weight: .semibold))
                Spacer()
                VStack(spacing: 22) {
                    Image(systemName: WrappedPresentation.titleSymbol(title))
                        .font(.system(size: 110, weight: .semibold))
                        .foregroundStyle(WrappedStyle.accent)
                    Text(WrappedPresentation.titleName(title))
                        .font(.system(size: 48, weight: .bold))
                        .multilineTextAlignment(.center)
                    Text(WrappedPresentation.titleDescription(title))
                        .font(.system(size: 30))
                        .foregroundStyle(WrappedStyle.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(40)
                .background(WrappedStyle.rowStrong, in: RoundedRectangle(cornerRadius: 32))
                Spacer()
            }
        }
    }
}

// MARK: - Card 8: tips

private struct TipsCardView: View {
    let model: WrappedModel

    var body: some View {
        let report = model.report
        WrappedCardFrame(card: .tips, year: report.period.year) {
            VStack(alignment: .leading, spacing: 24) {
                Eyebrow(text: WrappedPresentation.tipsEyebrow)
                Text(WrappedPresentation.tipsTitle)
                    .font(.system(size: 52, weight: .semibold))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                if report.tips.isEmpty {
                    Text(WrappedPresentation.tipsEmpty)
                        .font(.system(size: 34))
                        .foregroundStyle(WrappedStyle.secondary)
                }
                let backgrounds = [WrappedStyle.rowStrong, WrappedStyle.rowMedium, WrappedStyle.rowSoft]
                ForEach(Array(report.tips.enumerated()), id: \.offset) { index, tip in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 16) {
                            Text(String(format: "%02d", index + 1))
                                .font(.system(size: 34, weight: .bold, design: .rounded))
                                .foregroundStyle(WrappedStyle.eyebrow)
                            Text(tip.gesture.description)
                                .font(.system(size: 46, weight: .semibold))
                                .foregroundStyle(WrappedStyle.accent)
                                .accessibilityLabel(WrappedPresentation.gestureWords(tip.gesture))
                            Spacer()
                            Text(WrappedPresentation.tryIt)
                                .font(.system(size: 26))
                                .foregroundStyle(WrappedStyle.secondary)
                        }
                        // The name gets the full row width and may wrap, so it is never cut off.
                        Text(WrappedPresentation.title(for: tip.action))
                            .font(.system(size: 36, weight: .semibold))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 26)
                    .background(backgrounds[min(index, backgrounds.count - 1)], in: RoundedRectangle(cornerRadius: 28))
                }
                Spacer()
            }
        }
    }
}
