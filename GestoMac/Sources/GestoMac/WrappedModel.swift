import Foundation
import GestoCore
import Observation

/// The nine cards of the Wrapped in reading order (issue #217). The summary is the last card and the PNG.
enum WrappedCard: Int, CaseIterable {
    case total
    case timeSaved
    case topGestures
    case topApps
    case activeDay
    case months
    case title
    case tips
    case summary
}

/// Writes the summary card as a PNG. Implemented by the Mac layer; tests inject a fake.
@MainActor
protocol WrappedExporting {
    /// `true` if a file was written.
    func export(_ model: WrappedModel) -> Bool
}

/// The state of one open Wrapped: the report, the resolved names, the current card and the export outcome.
/// App names and shortcut titles are resolved once when the model is created, not while the window is drawn.
@MainActor
@Observable
final class WrappedModel {
    enum ExportState: Equatable {
        case idle
        case saved
        case failed
    }

    let report: WrappedReport
    let appNames: [String: String]
    let userShortcutTitles: [String: String]
    private(set) var card: WrappedCard = .total
    private(set) var exportState: ExportState = .idle
    private let exporter: any WrappedExporting

    init(
        report: WrappedReport,
        appName: (String) -> String?,
        userShortcutTitles: [String: String],
        exporter: any WrappedExporting
    ) {
        self.report = report
        self.exporter = exporter
        self.userShortcutTitles = userShortcutTitles
        var names: [String: String] = [:]
        for bundleIdentifier in Self.bundleIdentifiers(in: report) {
            if let name = appName(bundleIdentifier) {
                names[bundleIdentifier] = name
            }
        }
        self.appNames = names
    }

    var canGoBack: Bool {
        card != .total
    }

    var canGoForward: Bool {
        card != .summary
    }

    /// "Save as PNG" on the summary card, "Next" everywhere else.
    var primaryButtonTitle: String {
        card == .summary ? WrappedPresentation.savePNG : WrappedPresentation.next
    }

    func next() {
        guard let next = WrappedCard(rawValue: card.rawValue + 1) else { return }
        card = next
    }

    func previous() {
        guard let previous = WrappedCard(rawValue: card.rawValue - 1) else { return }
        card = previous
    }

    /// Exports on the summary card, moves on everywhere else.
    func primaryAction() {
        if card == .summary {
            export()
        } else {
            next()
        }
    }

    func export() {
        exportState = exporter.export(self) ? .saved : .failed
    }

    /// The name of an app, or its bundle identifier if the app is not installed.
    func appName(_ bundleIdentifier: String) -> String {
        appNames[bundleIdentifier] ?? bundleIdentifier
    }

    /// The text of an action, with app names and current shortcut titles resolved.
    func actionTitle(_ action: UsageAction) -> String {
        WrappedPresentation.title(
            for: action,
            appName: { self.appName($0) },
            userShortcutTitle: { self.userShortcutTitles[$0] }
        )
    }

    /// Every bundle identifier the report can show a name for.
    private static func bundleIdentifiers(in report: WrappedReport) -> Set<String> {
        var bundles = Set(report.topApps.map(\.bundleIdentifier))
        bundles.formUnion(report.topRingApps.map(\.bundleIdentifier))
        let actions = report.topGestures.map(\.mainAction) + report.months.compactMap { $0.topGesture?.mainAction }
        for action in actions {
            switch action {
            case .activateApp(let bundleIdentifier), .ringLaunch(let bundleIdentifier):
                bundles.insert(bundleIdentifier)
            default:
                break
            }
        }
        return bundles
    }
}
