import GestoCore
import SwiftUI
import Testing

@MainActor
@Suite("Overlay position preview (issue #177)")
struct OverlayPositionPreviewTests {
    @Test func hintInEnglish() {
        Localization.$override.withValue(.english) {
            #expect(OverlayPositionPreview.hint == "Drag the area to the position you want.")
        }
    }

    @Test func hintIsTheSharedGermanText() {
        #expect(OverlayPositionPreview.hint == "Ziehe die Fläche an die gewünschte Stelle.")
    }

    @Test func commitsThePositionTheGeometryComputes() {
        // The drag maths lives in GestoCore (OverlayPreviewGeometry); the view only passes its numbers on.
        var committed: [RelativePoint] = []
        let preview = OverlayPositionPreview(
            position: .bottomCenter,
            kind: .hud,
            placeholderTitle: "HUD",
            onCommit: { committed.append($0) }
        )
        preview.onCommit(OverlayPreviewGeometry.committedPoint(x: -50, y: -50, kind: preview.kind))
        #expect(committed == [RelativePoint(x: 0, y: 0)])
    }

    @Test func theViewKeepsItsInputs() {
        let preview = OverlayPositionPreview(position: .pointer, kind: .helpBar, placeholderTitle: "Hilfeleiste", onCommit: { _ in })
        #expect(preview.position == .pointer)
        #expect(preview.kind == .helpBar)
        #expect(preview.placeholderTitle == "Hilfeleiste")
    }
}
