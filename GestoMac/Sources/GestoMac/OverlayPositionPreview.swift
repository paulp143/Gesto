import GestoCore
import SwiftUI

/// Mini screen in the settings with a draggable placeholder for the HUD or the help bar (issue #177).
/// Only the end of a drag writes the setting. The geometry (sizes, margins, per-mille conversion) comes
/// from `OverlayPreviewGeometry` in GestoCore, shared with the Linux settings window.
///
/// "At the pointer" has no fixed place: the placeholder then sits in the center with a pointer symbol.
/// Dragging it switches to a fixed position. No animation, no timer.
struct OverlayPositionPreview: View {
    let position: OverlayPosition
    let kind: OverlayPreviewGeometry.Kind
    /// Short text inside the placeholder, for example "HUD".
    let placeholderTitle: String
    /// Called once when a drag ends, with the new position in per mille.
    let onCommit: @MainActor (RelativePoint) -> Void

    static var hint: String {
        Localization.text(
            de: "Ziehe die Fläche an die gewünschte Stelle.",
            en: "Drag the area to the position you want."
        )
    }

    /// Drag translation while the placeholder is moving; only local state, nothing is stored until it ends.
    @State private var dragOffset: CGSize = .zero

    var body: some View {
        let box = OverlayPreviewGeometry.placeholder(for: position, kind: kind)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8)
                .fill(.quaternary)
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.accentColor.opacity(0.35))
                .overlay {
                    HStack(spacing: 2) {
                        if position == .pointer {
                            Image(systemName: "cursorarrow")
                        }
                        Text(placeholderTitle)
                    }
                    .font(.caption2)
                }
                .frame(width: box.width, height: box.height)
                .offset(x: box.x + dragOffset.width, y: box.y + dragOffset.height)
                .transaction { $0.animation = nil }
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { dragOffset = $0.translation }
                        .onEnded { value in
                            onCommit(OverlayPreviewGeometry.committedPoint(
                                x: box.x + value.translation.width,
                                y: box.y + value.translation.height,
                                kind: kind
                            ))
                            dragOffset = .zero
                        }
                )
        }
        .frame(width: OverlayPreviewGeometry.width, height: OverlayPreviewGeometry.height)
        .accessibilityLabel(Self.hint)
    }
}
