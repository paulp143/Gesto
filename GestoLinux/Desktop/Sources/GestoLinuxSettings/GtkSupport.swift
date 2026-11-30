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

func onSpinChanged(_ spin: Widget, _ action: @escaping (Int) -> Void) {
    let box = Unmanaged.passRetained(IntClosureBox(action)).toOpaque()
    gesto_spin_connect_changed(spin, { context, value in
        guard let context else { return }
        Unmanaged<IntClosureBox>.fromOpaque(context).takeUnretainedValue().action(Int(value))
    }, box, releaseIntClosureBox)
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
