import GestoCore
import Testing
@testable import GestoLinuxKit

@Suite("Appearance pane model (issue #177)")
struct AppearancePaneModelTests {
    @Test func textsAreTheSharedGermanTexts() {
        // The same literals as the macOS pane (OverlaySettingsText).
        #expect(AppearancePaneModel.hudSectionTitle == "HUD")
        #expect(AppearancePaneModel.trailSectionTitle == "Linie")
        #expect(AppearancePaneModel.helpBarSectionTitle == "Hilfeleiste")
        #expect(AppearancePaneModel.recognitionSectionTitle == "Erkennung")
        #expect(AppearancePaneModel.positionTitle == "Position")
        #expect(AppearancePaneModel.previewHint == "Ziehe die Fläche an die gewünschte Stelle.")
        #expect(AppearancePaneModel.customPositionTitle == "Eigene Position")
        #expect(AppearancePaneModel.colorTitle == "Farbe")
        #expect(AppearancePaneModel.toleranceTitle == "Toleranz")
        #expect(AppearancePaneModel.toleranceSubtitle
            == "Strecke, die die Maus zurücklegen muss, bevor eine neue Richtung zählt. Kürzere Bewegungen gelten als Klick.")
        #expect(AppearancePaneModel.waylandHint
            == "Unter Wayland erscheinen HUD, Linie und Hilfeleiste nur mit GNOME. Hier wirken diese Einstellungen nur unter X11.")
    }

    @Test func presetTitlesFollowThePresetsThenTheCustomEntry() {
        #expect(AppearancePaneModel.presetTitles == [
            "Unten Mitte", "Mitte", "Oben Mitte", "Oben links", "Oben rechts", "Unten links", "Unten rechts", "Am Zeiger",
            "Eigene Position",
        ])
        #expect(AppearancePaneModel.presetTitles.count == OverlayPreset.allCases.count + 1)
    }

    @Test func selectedIndexIsThePresetOrTheCustomEntry() {
        for (index, preset) in OverlayPreset.allCases.enumerated() {
            #expect(AppearancePaneModel.selectedIndex(for: preset.position) == index, "\(preset)")
        }
        #expect(AppearancePaneModel.selectedIndex(for: .screen(RelativePoint(x: 333, y: 777))) == OverlayPreset.allCases.count)
    }

    @Test func positionForIndexIsThePresetOrNil() {
        for (index, preset) in OverlayPreset.allCases.enumerated() {
            #expect(AppearancePaneModel.position(forIndex: index) == preset.position)
        }
        // The custom entry and anything outside the list change nothing.
        #expect(AppearancePaneModel.position(forIndex: OverlayPreset.allCases.count) == nil)
        #expect(AppearancePaneModel.position(forIndex: -1) == nil)
        #expect(AppearancePaneModel.position(forIndex: 99) == nil)
    }

    @Test func stepAndValueTexts() {
        #expect(DirectionTolerance.Step.allCases.map(AppearancePaneModel.stepTitle) == ["niedrig", "mittel", "hoch"])
        #expect(AppearancePaneModel.trailWidthText(4) == "Linienbreite: 4 px")
        #expect(AppearancePaneModel.toleranceText(points: 20) == "20 px (mittel)")
        #expect(AppearancePaneModel.toleranceText(points: 10) == "10 px (niedrig)")
        #expect(AppearancePaneModel.toleranceText(points: 40) == "40 px (hoch)")
        #expect(AppearancePaneModel.toleranceText(points: 25) == "25 px")
    }

    @Test func theScaleRunsFromZeroToOneThousandAndRoundTrips() {
        #expect(AppearancePaneModel.scaleRange == 0...1000)
        #expect(AppearancePaneModel.scaleValue(forPoints: 5) == 0)
        #expect(AppearancePaneModel.scaleValue(forPoints: 10) == 250)
        #expect(AppearancePaneModel.scaleValue(forPoints: 20) == 500)
        #expect(AppearancePaneModel.scaleValue(forPoints: 40) == 750)
        #expect(AppearancePaneModel.scaleValue(forPoints: 80) == 1000)
        for points in DirectionTolerance.range {
            let value = AppearancePaneModel.scaleValue(forPoints: points)
            #expect(AppearancePaneModel.points(forScaleValue: value) == points, "\(points)")
        }
    }

    @Test func previewBoxIsTheRoundedPlaceholder() {
        let box = AppearancePaneModel.previewBox(position: OverlayPreset.topLeft.position, kind: .hud)
        #expect(box.x == 4 && box.y == 4)
        #expect(box.width == 35 && box.height == 13)
        #expect(!box.atPointer)
    }

    @Test func previewBoxMarksThePointerPosition() {
        let box = AppearancePaneModel.previewBox(position: .pointer, kind: .helpBar)
        #expect(box.atPointer)
        // Centered like the Core geometry says.
        let expected = OverlayPreviewGeometry.placeholder(for: .pointer, kind: .helpBar)
        #expect(box.x == Int(expected.x))
        #expect(box.y == Int(expected.y))
    }

    @Test func aDropIsConvertedByTheSharedPreviewGeometry() {
        #expect(AppearancePaneModel.committedPoint(boxX: -50, boxY: -50, kind: .hud) == RelativePoint(x: 0, y: 0))
        #expect(AppearancePaneModel.committedPoint(boxX: 1000, boxY: 1000, kind: .hud) == RelativePoint(x: 1000, y: 1000))
        let box = AppearancePaneModel.previewBox(position: .bottomCenter, kind: .hud)
        let point = AppearancePaneModel.committedPoint(boxX: box.x, boxY: box.y, kind: .hud)
        #expect(abs(point.x - 500) <= 7)
        #expect(abs(point.y - 1000) <= 7)
    }

    @Test func previewSizeIsTheSharedOne() {
        #expect(AppearancePaneModel.previewWidth == 288)
        #expect(AppearancePaneModel.previewHeight == 180)
    }

    // MARK: Advanced line settings (issue #350)

    @Test func theAdvancedTextsEqualMacOS() {
        Localization.$override.withValue(.german) {
            #expect(AppearancePaneModel.advancedTitle == "Erweitert")
            #expect(AppearancePaneModel.glowTitle == "Leuchten")
            #expect(AppearancePaneModel.arrowTitle == "Pfeil an der Spitze")
            #expect(AppearancePaneModel.arrowSizeTitle == "Pfeilgröße")
            #expect(AppearancePaneModel.percentText(120) == "120 %")
        }
        Localization.$override.withValue(.english) {
            #expect(AppearancePaneModel.glowTitle == "Glow")
            #expect(AppearancePaneModel.percentText(120) == "120%")
        }
    }

    @Test func confirmingTheShownAccentColorIsNoChoice() {
        let accent = AgentOverlayLayout.defaultTrailColor
        #expect(AppearancePaneModel.pickedColor(accent, current: .accent) == nil)
        #expect(AppearancePaneModel.pickedColor(0xFF0000, current: .accent) == .rgb(0xFF0000))
        // Coming from another colour it is one.
        #expect(AppearancePaneModel.pickedColor(accent, current: .rgb(0xFF0000)) == .rgb(accent))
    }

    @Test func theArrowSizeScaleGoesInStepsOfTenPercent() {
        #expect(AppearancePaneModel.arrowScaleSteps == 5...20)
        #expect(AppearancePaneModel.arrowPercent(forStep: 12) == 120)
        #expect(AppearancePaneModel.arrowStep(forPercent: 120) == 12)
        // A value stored in between is shown rounded; it is only written when the user moves the scale.
        #expect(AppearancePaneModel.arrowStep(forPercent: 115) == 12)
        #expect(AppearancePaneModel.arrowStep(forPercent: 50) == 5)
        #expect(AppearancePaneModel.arrowStep(forPercent: 200) == 20)
    }
}
