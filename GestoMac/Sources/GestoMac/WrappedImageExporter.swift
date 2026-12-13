import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Renders the summary card as a PNG of 1080×1920 pixels (issue #218): 540×960 points at scale 2.
@MainActor
enum WrappedImageRenderer {
    static let pixelSize = (width: 1080, height: 1920)

    /// The summary card, the image that is shared.
    static func pngData(model: WrappedModel) -> Data? {
        cardPNGData(card: .summary, model: model)
    }

    /// Any card at the same size and scale as the export. Used for the PNG export and for the card check.
    static func cardPNGData(card: WrappedCard, model: WrappedModel) -> Data? {
        let renderer = ImageRenderer(content: WrappedCardView(card: card, model: model).frame(width: 540, height: 960))
        renderer.scale = 2
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}

/// Asks where to save the PNG, then writes it atomically. Only the panel itself is not tested: save panels do
/// not work in `GestoMacTests`, which has no host app, so the smoke test covers it.
@MainActor
final class SavePanelWrappedExporter: WrappedExporting {
    private let chooseURL: @MainActor (String) -> URL?
    private let pngData: @MainActor (WrappedModel) -> Data?

    init(
        chooseURL: @escaping @MainActor (String) -> URL? = SavePanelWrappedExporter.runSavePanel,
        pngData: @escaping @MainActor (WrappedModel) -> Data? = { WrappedImageRenderer.pngData(model: $0) }
    ) {
        self.chooseURL = chooseURL
        self.pngData = pngData
    }

    /// The save panel with the suggested name and PNG as the only type. `nil` if the user cancels.
    static func runSavePanel(suggestedName: String) -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedName
        panel.allowedContentTypes = [.png]
        return panel.runModal() == .OK ? panel.url : nil
    }

    func export(_ model: WrappedModel) -> Bool {
        guard let data = pngData(model) else { return false }
        guard let url = chooseURL(WrappedPresentation.exportFileName(year: model.report.period.year)) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
