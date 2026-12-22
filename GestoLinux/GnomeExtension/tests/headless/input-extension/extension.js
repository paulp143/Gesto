// Types and moves for run.sh: virtual Clutter devices behind a D-Bus object on the private session bus of the test
// shell. It is not part of Gesto, never shipped, and does nothing in a shell that run.sh did not start.

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Shell from 'gi://Shell';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

const INTERFACE = `
<node>
  <interface name="io.github.paulp143.GestoTestInput">
    <method name="Key"><arg type="u" direction="in"/><arg type="b" direction="in"/></method>
    <method name="Button"><arg type="b" direction="in"/></method>
    <method name="Move"><arg type="d" direction="in"/><arg type="d" direction="in"/></method>
    <method name="Sweep"><arg type="u" direction="in"/><arg type="u" direction="in"/></method>
    <method name="Menu"><arg type="b" direction="in"/></method>
    <method name="Describe"><arg type="s" direction="out"/></method>
    <method name="Shot"><arg type="s" direction="in"/></method>
  </interface>
</node>`;

export default class GestoTestInput extends Extension {
    enable() {
        // Both must name the folder of one run of run.sh.
        const root = GLib.getenv('GESTO_HEADLESS_ROOT');
        if (!root || GLib.getenv('XDG_RUNTIME_DIR') !== `${root}/runtime`)
            return;
        const seat = Clutter.get_default_backend().get_default_seat();
        this._keyboard = seat.create_virtual_device(Clutter.InputDeviceType.KEYBOARD_DEVICE);
        this._pointer = seat.create_virtual_device(Clutter.InputDeviceType.POINTER_DEVICE);
        this._object = Gio.DBusExportedObject.wrapJSObject(INTERFACE, this);
        this._object.export(Gio.DBus.session, '/io/github/paulp143/GestoTestInput');
    }

    disable() {
        this._stopSweep();
        this._object?.unexport();
        this._object = null;
        this._keyboard = null;
        this._pointer = null;
    }

    /** `code` is an evdev code. */
    Key(code, isPressed) {
        this._keyboard.notify_key(GLib.get_monotonic_time(), code,
            isPressed ? Clutter.KeyState.PRESSED : Clutter.KeyState.RELEASED);
    }

    /** The left mouse button. */
    Button(isPressed) {
        this._pointer.notify_button(GLib.get_monotonic_time(), Clutter.BUTTON_PRIMARY,
            isPressed ? Clutter.ButtonState.PRESSED : Clutter.ButtonState.RELEASED);
    }

    Move(x, y) {
        this._pointer.notify_absolute_motion(GLib.get_monotonic_time(), x, y);
    }

    /** `steps` pointer movements back and forth, one every `interval` milliseconds; returns at once. */
    Sweep(steps, interval) {
        this._stopSweep();
        let step = 0;
        this._sweep = GLib.timeout_add(GLib.PRIORITY_DEFAULT, interval, () => {
            step += 1;
            this.Move(200 + step % 400, 300);
            if (step < steps)
                return GLib.SOURCE_CONTINUE;
            this._sweep = 0;
            return GLib.SOURCE_REMOVE;
        });
    }

    /** A menu of the shell itself, the one of the clock. */
    Menu(isOpen) {
        const {menu} = Main.panel.statusArea.dateMenu;
        if (isOpen)
            menu.open();
        else
            menu.close();
    }

    /** What Gesto's extension has on screen, found by the names of its actors. */
    Describe() {
        const find = name => Main.uiGroup.get_children().find(child => child.name === name);
        const pieces = find('gesto-trail')?.get_children() ?? [];
        const hud = find('gesto-hud');
        const shown = hud?.visible ? 'visible' : 'hidden';
        return `pieces=${pieces.length} hud=${hud ? shown : 'none'} style=${pieces[0]?.style ?? 'none'}`;
    }

    /** The virtual monitor as a PNG, only into the folder of the run; the file appears once it is complete. */
    Shot(path) {
        if (!path.startsWith(`${GLib.getenv('GESTO_HEADLESS_ROOT')}/`))
            return;
        const stream = Gio.File.new_for_path(path).replace(null, false, Gio.FileCreateFlags.NONE, null);
        new Shell.Screenshot().screenshot(false, stream, (screenshot, result) => {
            screenshot.screenshot_finish(result);
            stream.close(null);
        });
    }

    _stopSweep() {
        if (this._sweep)
            GLib.source_remove(this._sweep);
        this._sweep = 0;
    }
}
