import AppKit
import Foundation
import GestoCore
import Testing

/// The exporter that the model holds here. These tests call the exporter directly, never through the model.
@MainActor
private final class RecordingExporter: WrappedExporting {
    func export(_ model: WrappedModel) -> Bool {
        false
    }
}

@Suite("WrappedImageRenderer")
@MainActor
struct WrappedImageRendererTests {
    private static func model() -> WrappedModel {
        let report = WrappedReport(
            period: WrappedPeriod(year: 2027)!,
            totalGestures: 12480,
            countedDays: 330,
            topGestures: [
                GestureUsage(gesture: Gesture(.left), count: 880, share: 0.07, mainAction: .builtIn(.back)),
                GestureUsage(gesture: Gesture(.up, .down), count: 620, share: 0.05, mainAction: .builtIn(.find)),
            ],
            topApps: [AppUsage(bundleIdentifier: "com.apple.Safari", count: 3900, share: 0.31)],
            mostActiveDay: DayUsage(day: UsageDay(year: 2027, month: 3, day: 14)!, count: 212),
            longestStreak: Streak(first: UsageDay(year: 2027, month: 3, day: 1)!, last: UsageDay(year: 2027, month: 3, day: 23)!, length: 23),
            months: [],
            ringLaunches: 0,
            topRingApps: [],
            titleProfile: WrappedTitleProfile(total: 12480),
            title: .navigator,
            tips: []
        )
        return WrappedModel(
            report: report,
            appName: { $0 == "com.apple.Safari" ? "Safari" : nil },
            userShortcutTitles: [:],
            exporter: RecordingExporter()
        )
    }

    private static func pixelSize(of data: Data) -> (width: Int, height: Int)? {
        guard let rep = NSBitmapImageRep(data: data) else { return nil }
        return (rep.pixelsWide, rep.pixelsHigh)
    }

    @Test("the summary PNG has exactly 1080 by 1920 pixels")
    func pngSize() throws {
        let data = try #require(WrappedImageRenderer.pngData(model: Self.model()))
        let size = try #require(Self.pixelSize(of: data))
        #expect(size.width == WrappedImageRenderer.pixelSize.width)
        #expect(size.height == WrappedImageRenderer.pixelSize.height)
    }

    @Test("export writes the PNG to the chosen URL and suggests the file name")
    func exportWritesFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let target = directory.appendingPathComponent("chosen.png")

        var suggested: String?
        let exporter = SavePanelWrappedExporter(chooseURL: { name in
            suggested = name
            return target
        })
        let saved = exporter.export(Self.model())

        #expect(saved)
        #expect(suggested == "Gesto-Wrapped-2027.png")
        #expect(FileManager.default.fileExists(atPath: target.path))
    }

    @Test("a write that fails reports failure and creates no file")
    func writeFailure() {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("never-created")
        let exporter = SavePanelWrappedExporter(
            chooseURL: { _ in missing.appendingPathComponent("card.png") },
            pngData: { _ in Data([0x89, 0x50, 0x4E, 0x47]) }
        )
        #expect(!exporter.export(Self.model()))
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }

    @Test("a cancelled save panel writes nothing and reports failure")
    func cancelledWritesNothing() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let exporter = SavePanelWrappedExporter(chooseURL: { _ in nil })
        #expect(!exporter.export(Self.model()))
        let contents = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(contents.isEmpty)
    }

    @Test("without image data the save panel is never shown")
    func noDataNoPanel() {
        var asked = false
        let exporter = SavePanelWrappedExporter(
            chooseURL: { _ in
                asked = true
                return nil
            },
            pngData: { _ in nil }
        )
        #expect(!exporter.export(Self.model()))
        #expect(!asked)
    }
}
