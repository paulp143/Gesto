#if DEBUG
import AppKit
import GestoCore
import Observation
import os

/// Debug-only owner of the fixture recording (issue #8): start, stop, folder choice, export.
@MainActor
@Observable
final class StrokeRecordingController {
    private(set) var isRecording = false
    private(set) var recordedStrokeCount = 0
    private(set) var isFull = false

    @ObservationIgnored private var tap: MacGestureEventTap?
    private static let logger = Logger(subsystem: "com.paulp143.gesto", category: "recording")

    /// Menu binding target: setting `true` starts, setting `false` stops and exports.
    var isRecordingRequested: Bool {
        get { isRecording }
        set {
            if newValue {
                startRecording()
            } else {
                stopRecording()
            }
        }
    }

    /// Connects the event tap once it exists (after launch). Toggling before that is a no-op.
    func attach(_ tap: MacGestureEventTap) {
        self.tap = tap
    }

    private func startRecording() {
        guard !isRecording else { return }
        guard let tap else {
            Self.logger.error("Recording requested before the event tap exists")
            return
        }
        recordedStrokeCount = 0
        isFull = false
        tap.startRecording { [weak self] count, full in
            self?.recordedStrokeCount = count
            self?.isFull = full
        }
        isRecording = true
        Self.logger.info("Recording started")
    }

    /// Stops the tap recording, resets the counters and, if strokes exist, schedules
    /// `export(_:)` on the next main-actor turn so it runs after menu tracking ended.
    private func stopRecording() {
        guard isRecording, let tap else { return }
        let strokes = tap.stopRecording()
        isRecording = false
        recordedStrokeCount = 0
        isFull = false
        Self.logger.info("Recording stopped with \(strokes.count, privacy: .public) strokes")
        guard !strokes.isEmpty else { return }
        Task { @MainActor [weak self] in
            self?.export(strokes)
        }
    }

    /// Activates the app, asks for a folder, writes on OK, discards on Cancel.
    private func export(_ strokes: [[GesturePoint]]) {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Speichern"
        panel.message = "Ordner für \(strokes.count) aufgezeichnete Mausbahnen wählen"
        guard panel.runModal() == .OK, let directory = panel.url else {
            Self.logger.info("Recording discarded")
            return
        }
        do {
            let urls = try FixtureDirectoryWriter.write(strokes, to: directory)
            Self.logger.info("Exported \(urls.count, privacy: .public) fixtures")
            NSWorkspace.shared.activateFileViewerSelecting(urls)
        } catch {
            presentFailure(error, total: strokes.count)
        }
    }

    private func presentFailure(_ error: FixtureExportError, total: Int) {
        let written = error.writtenFiles.count
        Self.logger.error("Export failed after \(written, privacy: .public) of \(total, privacy: .public) files")
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Mausbahnen konnten nicht gespeichert werden"
        alert.informativeText = "\(error.underlying.localizedDescription)\n\(written) von \(total) Dateien wurden geschrieben."
        alert.runModal()
    }
}
#endif
