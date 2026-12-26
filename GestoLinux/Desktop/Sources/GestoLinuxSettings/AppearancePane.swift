#if os(Linux)
import CGestoGtk
import Glibc
import GestoCore
import GestoLinuxKit

/// The "Darstellung" tab (issue #177): where the HUD and the help bar appear, the look of the trail line and
/// the minimum stroke segment. The same options and texts as on macOS; the texts come from
/// `AppearancePaneModel`, the placement maths from GestoCore.
///
/// Under Wayland only GNOME with the active extension draws; otherwise the HUD, trail and help bar sections are
/// greyed out with a hint (`GnomeSectionModel` decides). The tolerance stays usable: the recognition runs anyway.
final class AppearancePane {
    /// The page: a scrolled window around the sections.
    let root: Widget

    private let controller: SettingsController
    private let session: LinuxSession
    private let waylandHint: Widget
    /// The HUD, trail and help bar sections: locked where nothing draws them.
    private var drawingSections: [Widget] = []
    private let hudPreview: Widget
    private let hudDropdown: Widget
    private let helpBarPreview: Widget
    private let helpBarDropdown: Widget
    private let trailWidthLabel: Widget
    private let trailWidthSpin: Widget
    private let colorButton: Widget
    private let colorReset: Widget
    private let glowSwitch: Widget
    private let arrowSwitch: Widget
    private let arrowSizeRow: Widget
    private let arrowSizeScale: Widget
    private let arrowSizeLabel: Widget
    private let effectsReset: Widget
    private let toleranceScale: Widget
    private let toleranceSpin: Widget
    private let toleranceLabel: Widget
    /// Set while the widgets are updated from the settings, so their signals do not write the values back.
    private var isApplying = false
    /// How long the tolerance scale must rest before its value is written.
    private static let scaleSettleMilliseconds: UInt32 = 250

    init(controller: SettingsController, session: LinuxSession) {
        self.controller = controller
        self.session = session
        let content = gesto_box_new(1, 12)!
        gesto_widget_set_margins(content, 16)
        root = gesto_scrolled_new(content)!

        waylandHint = hint("")
        gesto_box_append(content, waylandHint)

        // HUD.
        let hudSection = gesto_box_new(1, 8)!
        gesto_box_append(hudSection, heading(AppearancePaneModel.hudSectionTitle))
        hudPreview = Self.makePreview()
        gesto_box_append(hudSection, hudPreview)
        gesto_box_append(hudSection, hint(AppearancePaneModel.previewHint))
        hudDropdown = Self.makeDropdown()
        gesto_box_append(hudSection, settingsRow(AppearancePaneModel.positionTitle, control: hudDropdown))
        gesto_box_append(content, hudSection)

        // Trail line.
        let trailSection = gesto_box_new(1, 8)!
        gesto_box_append(trailSection, heading(AppearancePaneModel.trailSectionTitle))
        trailWidthSpin = gesto_spin_new(
            Int32(TrailStyle.widthRange.lowerBound),
            Int32(TrailStyle.widthRange.upperBound)
        )
        trailWidthLabel = gesto_label_new(AppearancePaneModel.trailWidthText(TrailStyle.defaultWidth))
        gesto_widget_set_hexpand(trailWidthLabel, 1)
        let widthRow = gesto_box_new(0, 12)!
        gesto_box_append(widthRow, trailWidthLabel)
        gesto_box_append(widthRow, trailWidthSpin)
        gesto_box_append(trailSection, widthRow)
        colorReset = gesto_button_new("↺")
        gesto_widget_set_tooltip(colorReset, Localization.text(de: "Auf Standard zurücksetzen", en: "Reset to Default"))
        colorButton = gesto_color_button_new()
        let colorControls = gesto_box_new(0, 8)!
        gesto_box_append(colorControls, colorReset)
        gesto_box_append(colorControls, colorButton)
        gesto_box_append(trailSection, settingsRow(AppearancePaneModel.colorTitle, control: colorControls))

        let advanced = gesto_box_new(1, 8)!
        glowSwitch = gesto_switch_new()
        gesto_box_append(advanced, settingsRow(AppearancePaneModel.glowTitle, control: glowSwitch))
        gesto_box_append(advanced, hint(AppearancePaneModel.glowSubtitle))
        arrowSwitch = gesto_switch_new()
        gesto_box_append(advanced, settingsRow(AppearancePaneModel.arrowTitle, control: arrowSwitch))
        gesto_box_append(advanced, hint(AppearancePaneModel.arrowSubtitle))
        arrowSizeRow = gesto_box_new(1, 4)
        arrowSizeLabel = gesto_label_new("")
        gesto_box_append(arrowSizeRow, settingsRow(AppearancePaneModel.arrowSizeTitle, control: arrowSizeLabel))
        arrowSizeScale = gesto_scale_new(
            Int32(AppearancePaneModel.arrowScaleSteps.lowerBound), Int32(AppearancePaneModel.arrowScaleSteps.upperBound)
        )
        gesto_box_append(arrowSizeRow, arrowSizeScale)
        gesto_box_append(advanced, arrowSizeRow)
        effectsReset = gesto_button_new("↺")
        gesto_widget_set_tooltip(effectsReset, Localization.text(de: "Auf Standard zurücksetzen", en: "Reset to Default"))
        gesto_box_append(advanced, effectsReset)
        gesto_box_append(trailSection, gesto_expander_new(AppearancePaneModel.advancedTitle, advanced))
        gesto_box_append(content, trailSection)

        // Help bar.
        let helpBarSection = gesto_box_new(1, 8)!
        gesto_box_append(helpBarSection, heading(AppearancePaneModel.helpBarSectionTitle))
        helpBarPreview = Self.makePreview()
        gesto_box_append(helpBarSection, helpBarPreview)
        gesto_box_append(helpBarSection, hint(AppearancePaneModel.previewHint))
        helpBarDropdown = Self.makeDropdown()
        gesto_box_append(helpBarSection, settingsRow(AppearancePaneModel.positionTitle, control: helpBarDropdown))
        gesto_box_append(content, helpBarSection)

        // Recognition: stays usable under Wayland.
        gesto_box_append(content, heading(AppearancePaneModel.recognitionSectionTitle))
        gesto_box_append(content, hint(AppearancePaneModel.toleranceSubtitle))
        toleranceScale = gesto_scale_new(
            Int32(AppearancePaneModel.scaleRange.lowerBound),
            Int32(AppearancePaneModel.scaleRange.upperBound)
        )
        for step in DirectionTolerance.Step.allCases {
            gesto_scale_add_mark(
                toleranceScale,
                Int32(AppearancePaneModel.scaleValue(forPoints: step.points)),
                AppearancePaneModel.stepTitle(step)
            )
        }
        gesto_box_append(content, toleranceScale)
        toleranceSpin = gesto_spin_new(
            Int32(DirectionTolerance.range.lowerBound),
            Int32(DirectionTolerance.range.upperBound)
        )
        toleranceLabel = gesto_label_new("")
        gesto_widget_set_hexpand(toleranceLabel, 1)
        let toleranceRow = gesto_box_new(0, 12)!
        gesto_box_append(toleranceRow, toleranceLabel)
        gesto_box_append(toleranceRow, toleranceSpin)
        gesto_box_append(content, toleranceRow)

        drawingSections = [hudSection, trailSection, helpBarSection]
        gnomeStateChanged(nil)

        connectSignals()
        apply(controller.settings)
        controller.onChange { [unowned self] settings in self.apply(settings) }
    }

    /// Locks or unlocks what is drawn, after the session and the state of the GNOME extension.
    func gnomeStateChanged(_ state: GnomeExtensionState?) {
        let isEditable = GnomeSectionModel.drawingSettingsAreEditable(session: session, state: state)
        for section in drawingSections {
            gesto_widget_set_sensitive(section, isEditable ? 1 : 0)
        }
        let text = GnomeSectionModel.appearanceHint(session: session, state: state)
        gesto_label_set_text(waylandHint, text ?? "")
        gesto_widget_set_visible(waylandHint, text == nil ? 0 : 1)
    }

    // MARK: Building

    private static func makePreview() -> Widget {
        gesto_position_preview_new(Int32(AppearancePaneModel.previewWidth), Int32(AppearancePaneModel.previewHeight))!
    }

    /// The presets and the "Eigene Position" entry. The strings are copied by GTK, so they are freed here.
    private static func makeDropdown() -> Widget {
        let copies: [UnsafeMutablePointer<CChar>?] = AppearancePaneModel.presetTitles.map { strdup($0) }
        defer { copies.forEach { free($0) } }
        let pointers: [UnsafePointer<CChar>?] = copies.map { $0.map { UnsafePointer($0) } }
        return gesto_dropdown_new(pointers, Int32(pointers.count))!
    }

    // MARK: Signals

    private func connectSignals() {
        onPreviewDrop(hudPreview) { [unowned self] x, y in
            let point = AppearancePaneModel.committedPoint(boxX: x, boxY: y, kind: .hud)
            controller.change { $0.hudPosition = .screen(point) }
        }
        onPreviewDrop(helpBarPreview) { [unowned self] x, y in
            let point = AppearancePaneModel.committedPoint(boxX: x, boxY: y, kind: .helpBar)
            controller.change { $0.helpBarPosition = .screen(point) }
        }
        onDropdownSelected(hudDropdown) { [unowned self] index in
            guard !isApplying else { return }
            guard let position = AppearancePaneModel.position(forIndex: index) else {
                apply(controller.settings) // Localization.text(de: "Eigene Position", en: "Custom Position") cannot be chosen: show the truth again.
                return
            }
            controller.change { $0.hudPosition = position }
        }
        onDropdownSelected(helpBarDropdown) { [unowned self] index in
            guard !isApplying else { return }
            guard let position = AppearancePaneModel.position(forIndex: index) else {
                apply(controller.settings)
                return
            }
            controller.change { $0.helpBarPosition = position }
        }
        onSpinChanged(trailWidthSpin) { [unowned self] width in
            guard !isApplying else { return }
            controller.change { $0.setTrailWidth(width) }
        }
        onClicked(colorReset) { [unowned self] in
            controller.change { ResettableSetting.trailColor.reset(in: &$0) }
        }
        onSwitchChanged(glowSwitch) { [unowned self] isOn in
            guard !isApplying else { return }
            controller.change { $0.trailEffects.showsGlow = isOn }
        }
        onSwitchChanged(arrowSwitch) { [unowned self] isOn in
            guard !isApplying else { return }
            controller.change { $0.trailEffects.showsArrow = isOn }
        }
        onScaleChanged(arrowSizeScale) { [unowned self] step in
            gesto_label_set_text(arrowSizeLabel, AppearancePaneModel.percentText(AppearancePaneModel.arrowPercent(forStep: step)))
        }
        onScaleSettled(arrowSizeScale, milliseconds: Self.scaleSettleMilliseconds) { [unowned self] step in
            // A value set by `apply` settles too; a stored value in between steps is left alone.
            guard step != AppearancePaneModel.arrowStep(forPercent: controller.settings.trailEffects.arrowScalePercent) else {
                return
            }
            controller.change { $0.trailEffects.setArrowScalePercent(AppearancePaneModel.arrowPercent(forStep: step)) }
        }
        onClicked(effectsReset) { [unowned self] in
            controller.change { $0.trailEffects = .default }
        }
        onColorChanged(colorButton) { [unowned self] rgb in
            guard !isApplying,
                  let picked = AppearancePaneModel.pickedColor(rgb, current: controller.settings.trailStyle.color)
            else { return }
            controller.change { $0.setTrailColor(picked) }
        }
        // While the scale moves only the text follows; the setting is written once it rests, so a drag does
        // not rewrite the settings file (and wake the daemon) for every step.
        onScaleChanged(toleranceScale) { [unowned self] value in
            gesto_label_set_text(toleranceLabel, AppearancePaneModel.toleranceText(points: AppearancePaneModel.points(forScaleValue: value)))
        }
        onScaleSettled(toleranceScale, milliseconds: Self.scaleSettleMilliseconds) { [unowned self] value in
            let points = AppearancePaneModel.points(forScaleValue: value)
            // A value set by `apply` settles too; it equals the setting, so nothing is written back.
            guard points != controller.settings.directionTolerance else { return }
            controller.change { $0.setDirectionTolerance(points) }
        }
        onSpinChanged(toleranceSpin) { [unowned self] points in
            guard !isApplying else { return }
            controller.change { $0.setDirectionTolerance(points) }
        }
    }

    /// Puts the settings on the widgets without writing anything back.
    private func apply(_ settings: GestoSettings) {
        isApplying = true
        defer { isApplying = false }

        show(settings.hudPosition, kind: .hud, preview: hudPreview, dropdown: hudDropdown)
        show(settings.helpBarPosition, kind: .helpBar, preview: helpBarPreview, dropdown: helpBarDropdown)

        let style = settings.trailStyle
        gesto_label_set_text(trailWidthLabel, AppearancePaneModel.trailWidthText(style.width))
        gesto_spin_set_value(trailWidthSpin, Int32(style.width))
        gesto_widget_set_sensitive(colorReset, ResettableSetting.trailColor.isModified(in: settings) ? 1 : 0)
        if case .rgb(let value) = style.color {
            gesto_color_button_set_rgb(colorButton, value)
        } else {
            gesto_color_button_set_rgb(colorButton, AgentOverlayLayout.defaultTrailColor)
        }

        let effects = settings.trailEffects
        gesto_switch_set_active(glowSwitch, effects.showsGlow ? 1 : 0)
        gesto_switch_set_active(arrowSwitch, effects.showsArrow ? 1 : 0)
        gesto_widget_set_visible(arrowSizeRow, effects.showsArrow ? 1 : 0)
        let step = AppearancePaneModel.arrowStep(forPercent: effects.arrowScalePercent)
        if Int(gesto_scale_get_value(arrowSizeScale)) != step { gesto_scale_set_value(arrowSizeScale, Int32(step)) }
        gesto_label_set_text(arrowSizeLabel, AppearancePaneModel.percentText(effects.arrowScalePercent))
        gesto_widget_set_sensitive(effectsReset, effects == .default ? 0 : 1)

        let points = settings.directionTolerance
        // Moved only if it does not show this value already, so the thumb never jumps under the pointer.
        if AppearancePaneModel.points(forScaleValue: Int(gesto_scale_get_value(toleranceScale))) != points {
            gesto_scale_set_value(toleranceScale, Int32(AppearancePaneModel.scaleValue(forPoints: points)))
        }
        gesto_spin_set_value(toleranceSpin, Int32(points))
        gesto_label_set_text(toleranceLabel, AppearancePaneModel.toleranceText(points: points))
    }

    private func show(_ position: OverlayPosition, kind: OverlayPreviewGeometry.Kind, preview: Widget, dropdown: Widget) {
        let box = AppearancePaneModel.previewBox(position: position, kind: kind)
        gesto_position_preview_set_box(
            preview, Int32(box.x), Int32(box.y), Int32(box.width), Int32(box.height), box.atPointer ? 1 : 0
        )
        gesto_dropdown_set_selected(dropdown, Int32(AppearancePaneModel.selectedIndex(for: position)))
    }
}
#endif
