// Types and moves for run.sh: virtual Clutter devices behind a D-Bus object on the private session bus of the test
// shell. It is not part of Gesto, never shipped, and does nothing in a shell that run.sh did not start.

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const INTERFACE = `
<node>
  <interface name="io.github.paulp143.GestoTestInput">
    <method name="Key"><arg type="u" direction="in"/><arg type="b" direction="in"/></method>
    <method name="Button"><arg type="b" direction="in"/></method>
    <method name="Move"><arg type="d" direction="in"/><arg type="d" direction="in"/></method>
  </interface>
</node>`;

export default class GestoTestInput extends Extension {
    enable() {
        if (!GLib.getenv('GESTO_HEADLESS_ROOT'))
            return;
        const seat = Clutter.get_default_backend().get_default_seat();
        this._keyboard = seat.create_virtual_device(Clutter.InputDeviceType.KEYBOARD_DEVICE);
        this._pointer = seat.create_virtual_device(Clutter.InputDeviceType.POINTER_DEVICE);
        this._object = Gio.DBusExportedObject.wrapJSObject(INTERFACE, this);
        this._object.export(Gio.DBus.session, '/io/github/paulp143/GestoTestInput');
    }

    disable() {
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
}
