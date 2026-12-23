#if os(Linux)
import CGestoGtk
import Foundation

/// A GTK widget as the C layer hands it out: a plain pointer, so no GTK types appear in Swift.
typealias Widget = UnsafeMutableRawPointer

/// A Swift closure behind a C callback. Retained for as long as GLib keeps the callback, released by
/// the release function that GLib calls when the callback is dropped.
final class ClosureBox {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
}

/// Same for callbacks that carry an integer.
final class IntClosureBox {
    let action: (Int) -> Void
    init(_ action: @escaping (Int) -> Void) { self.action = action }
}

/// Same for callbacks that carry the text of an entry.
final class TextClosureBox {
    let action: (String) -> Void
    init(_ action: @escaping (String) -> Void) { self.action = action }
}

/// Same for callbacks that carry a point (the drop position of the preview).
final class PointClosureBox {
    let action: (Int, Int) -> Void
    init(_ action: @escaping (Int, Int) -> Void) { self.action = action }
}

/// Same for the drawing area: phase and point of the stroke.
final class StrokeClosureBox {
    let action: (Int32, Double, Double) -> Void
    init(_ action: @escaping (Int32, Double, Double) -> Void) { self.action = action }
}

private let releaseStrokeClosureBox: gesto_release = { context in
    if let context { Unmanaged<StrokeClosureBox>.fromOpaque(context).release() }
}

private let releaseTextClosureBox: gesto_release = { context in
    if let context { Unmanaged<TextClosureBox>.fromOpaque(context).release() }
}

private let releasePointClosureBox: gesto_release = { context in
    if let context { Unmanaged<PointClosureBox>.fromOpaque(context).release() }
}

private let releaseClosureBox: gesto_release = { context in
    if let context { Unmanaged<ClosureBox>.fromOpaque(context).release() }
}

private let releaseIntClosureBox: gesto_release = { context in
    if let context { Unmanaged<IntClosureBox>.fromOpaque(context).release() }
}

func onClicked(_ button: Widget, _ action: @escaping () -> Void) {
    let box = Unmanaged.passRetained(ClosureBox(action)).toOpaque()
    gesto_button_connect_clicked(button, { context in
        guard let context else { return }
        Unmanaged<ClosureBox>.fromOpaque(context).takeUnretainedValue().action()
    }, box, releaseClosureBox)
}

func onSwitchChanged(_ toggle: Widget, _ action: @escaping (Bool) -> Void) {
    let box = Unmanaged.passRetained(IntClosureBox { action($0 != 0) }).toOpaque()
    gesto_switch_connect_active(toggle, { context, value in
        guard let context else { return }
        Unmanaged<IntClosureBox>.fromOpaque(context).takeUnretainedValue().action(Int(value))
    }, box, releaseIntClosureBox)
}

/// Runs `action(isActive)` whenever `window` gains or loses focus (issue #252).
func onWindowActiveChanged(_ window: Widget, _ action: @escaping (Bool) -> Void) {
    let box = Unmanaged.passRetained(IntClosureBox { action($0 != 0) }).toOpaque()
    gesto_window_connect_active(window, { context, value in
        guard let context else { return }
        Unmanaged<IntClosureBox>.fromOpaque(context).takeUnretainedValue().action(Int(value))
    }, box, releaseIntClosureBox)
}

func onSpinChanged(_ spin: Widget, _ action: @escaping (Int) -> Void) {
    let box = Unmanaged.passRetained(IntClosureBox(action)).toOpaque()
    gesto_spin_connect_changed(spin, { context, value in
        guard let context else { return }
        Unmanaged<IntClosureBox>.fromOpaque(context).takeUnretainedValue().action(Int(value))
    }, box, releaseIntClosureBox)
}

func onScaleChanged(_ scale: Widget, _ action: @escaping (Int) -> Void) {
    let box = Unmanaged.passRetained(IntClosureBox(action)).toOpaque()
    gesto_scale_connect_changed(scale, { context, value in
        guard let context else { return }
        Unmanaged<IntClosureBox>.fromOpaque(context).takeUnretainedValue().action(Int(value))
    }, box, releaseIntClosureBox)
}

/// Called once the scale rests for `milliseconds`, not for every step of a drag.
func onScaleSettled(_ scale: Widget, milliseconds: UInt32, _ action: @escaping (Int) -> Void) {
    let box = Unmanaged.passRetained(IntClosureBox(action)).toOpaque()
    gesto_scale_connect_settled(scale, milliseconds, { context, value in
        guard let context else { return }
        Unmanaged<IntClosureBox>.fromOpaque(context).takeUnretainedValue().action(Int(value))
    }, box, releaseIntClosureBox)
}

func onDropdownSelected(_ dropdown: Widget, _ action: @escaping (Int) -> Void) {
    let box = Unmanaged.passRetained(IntClosureBox(action)).toOpaque()
    gesto_dropdown_connect_selected(dropdown, { context, value in
        guard let context else { return }
        Unmanaged<IntClosureBox>.fromOpaque(context).takeUnretainedValue().action(Int(value))
    }, box, releaseIntClosureBox)
}

/// `rgb` is 0xRRGGBB.
func onColorChanged(_ button: Widget, _ action: @escaping (UInt32) -> Void) {
    let box = Unmanaged.passRetained(IntClosureBox { action(UInt32(truncatingIfNeeded: $0)) }).toOpaque()
    gesto_color_button_connect_changed(button, { context, value in
        guard let context else { return }
        Unmanaged<IntClosureBox>.fromOpaque(context).takeUnretainedValue().action(Int(value))
    }, box, releaseIntClosureBox)
}

func onSearchChanged(_ entry: Widget, _ action: @escaping (String) -> Void) {
    let box = Unmanaged.passRetained(TextClosureBox(action)).toOpaque()
    gesto_search_entry_connect_changed(entry, { context, text in
        guard let context else { return }
        Unmanaged<TextClosureBox>.fromOpaque(context).takeUnretainedValue().action(text.map { String(cString: $0) } ?? "")
    }, box, releaseTextClosureBox)
}

/// Every point of a stroke drawn into `area`; `phase` is a `GestureDrawing.Phase` raw value (issue #343).
func onStrokeDrawn(_ area: Widget, _ action: @escaping (Int32, Double, Double) -> Void) {
    let box = Unmanaged.passRetained(StrokeClosureBox(action)).toOpaque()
    gesto_stroke_area_connect(area, { context, phase, x, y in
        guard let context else { return }
        Unmanaged<StrokeClosureBox>.fromOpaque(context).takeUnretainedValue().action(phase, x, y)
    }, box, releaseStrokeClosureBox)
}

/// Called with the new top-left corner of the placeholder, in the preview's pixels, when a drag ends.
func onPreviewDrop(_ preview: Widget, _ action: @escaping (Int, Int) -> Void) {
    let box = Unmanaged.passRetained(PointClosureBox(action)).toOpaque()
    gesto_position_preview_connect_drop(preview, { context, x, y in
        guard let context else { return }
        Unmanaged<PointClosureBox>.fromOpaque(context).takeUnretainedValue().action(Int(x), Int(y))
    }, box, releasePointClosureBox)
}

/// Starts a program without blocking the window. `onExit` gets the exit code, -1 if it ended by a signal;
/// `false` if the program could not be started at all.
@discardableResult
func spawn(_ arguments: [String], onExit: @escaping (Int) -> Void) -> Bool {
    let copies: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) }
    defer { copies.forEach { free($0) } }
    let argv: [UnsafePointer<CChar>?] = copies.map { $0.map { UnsafePointer($0) } } + [nil]
    let box = Unmanaged.passRetained(IntClosureBox(onExit)).toOpaque()
    return gesto_spawn_async(argv, { context, code in
        guard let context else { return }
        Unmanaged<IntClosureBox>.fromOpaque(context).takeUnretainedValue().action(Int(code))
    }, box, releaseIntClosureBox) == 1
}

/// Runs `action` on the next pass of the main loop, outside the signal that asked for it. Used to rebuild
/// widgets from the handler of one of their own children: GTK must not lose a widget while its signal runs.
func afterCurrentEvent(_ action: @escaping () -> Void) {
    let box = Unmanaged.passRetained(ClosureBox(action)).toOpaque()
    _ = gesto_timeout_once(0, { context in
        guard let context else { return }
        Unmanaged<ClosureBox>.fromOpaque(context).takeUnretainedValue().action()
    }, box, releaseClosureBox)
}

/// Runs `action` once after `milliseconds` on the GLib main loop (issue #252). Not repeated.
func afterDelay(milliseconds: UInt32, _ action: @escaping () -> Void) {
    let box = Unmanaged.passRetained(ClosureBox(action)).toOpaque()
    _ = gesto_timeout_once(milliseconds, { context in
        guard let context else { return }
        Unmanaged<ClosureBox>.fromOpaque(context).takeUnretainedValue().action()
    }, box, releaseClosureBox)
}

// MARK: Building blocks

/// A heading above a group of rows.
func heading(_ text: String) -> Widget {
    let label = gesto_label_new(text)!
    gesto_widget_add_class(label, "title-4")
    return label
}

/// Explanatory text under a row or a heading.
func hint(_ text: String) -> Widget {
    let label = gesto_label_new(text)!
    gesto_label_set_wrap(label, 1)
    gesto_widget_add_class(label, "dim-label")
    return label
}

/// A title on the left, the control on the right.
func settingsRow(_ title: String, control: Widget) -> Widget {
    let row = gesto_box_new(0, 12)!
    let label = gesto_label_new(title)!
    gesto_widget_set_hexpand(label, 1)
    gesto_box_append(row, label)
    gesto_box_append(row, control)
    return row
}
#endif
