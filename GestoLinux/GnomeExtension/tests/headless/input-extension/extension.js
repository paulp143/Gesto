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
    <method name="SecondaryButton"><arg type="b" direction="in"/></method>
    <method name="Move"><arg type="d" direction="in"/><arg type="d" direction="in"/></method>
    <method name="Sweep"><arg type="u" direction="in"/><arg type="u" direction="in"/></method>
    <method name="Menu"><arg type="b" direction="in"/></method>
    <method name="Describe"><arg type="s" direction="out"/></method>
    <method name="FocusedWindow"><arg type="s" direction="out"/></method>
    <method name="Shot"><arg type="s" direction="in"/></method>
    <method name="Text"><arg type="s" direction="in"/><arg type="u" direction="in"/></method>
    <method name="FrameTimes"><arg type="b" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="out"/></method>
  </interface>
</node>`;

/** The measured line: three times what it holds, so it is thinned out, so many per frame as fast movement gives. */
const MEASURED_PIECES = 1536;
const PIECES_PER_FRAME = 8;

/** Point `index` of a path in rows across the whole monitor of 1280x720. */
function measuredPoint(index) {
    const column = index % 64;
    const row = Math.floor(index / 64);
    // The zigzag leaves no point flat, as a scribble does.
    return [10 + 20 * (row % 2 === 0 ? column : 63 - column), 20 + 28 * row + 8 * (column % 2)];
}

/** Gesto's own overlay, in this shell. */
function gestoOverlay() {
    return Main.extensionManager.lookup('gesto@paulp143.github.io').stateObj._overlay;
}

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
        this._stopMeasuring();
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

    /** The right mouse button: in an app it opens the context menu. */
    SecondaryButton(isPressed) {
        this._pointer.notify_button(GLib.get_monotonic_time(), Clutter.BUTTON_SECONDARY,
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
        const isShown = name => Main.uiGroup.get_children().some(child => child.name === name && child.visible);
        const menu = isShown('gesto-menu') ? 'open' : 'none';
        const help = isShown('gesto-help') ? 'visible' : 'none';
        return `pieces=${pieces.length} hud=${hud ? shown : 'none'} menu=${menu} help=${help} `
            + `style=${pieces[0]?.style ?? 'none'} `
            + `glow=${Main.uiGroup.get_children().filter(child => child.name === 'gesto-glow').length}`;
    }

    /** The window in focus, by its class and kind only (never its title, which may hold an address). */
    FocusedWindow() {
        const window = global.display.focus_window;
        const windows = global.get_window_actors().map(actor => actor.meta_window)
            .filter(candidate => candidate.get_window_type() === 0);
        return window
            ? `class=${window.get_wm_class()} type=${window.get_window_type()} normal-windows=${windows.length}`
            : `none normal-windows=${windows.length}`;
    }

    /**
     * The virtual monitor as a PNG, only into the folder of the run. It is written to a file of its own and renamed
     * once the stream is closed, so the file under `path` is there only when it is complete.
     */
    Shot(path) {
        if (!path.startsWith(`${GLib.getenv('GESTO_HEADLESS_ROOT')}/`))
            return;
        const partial = Gio.File.new_for_path(`${path}.part`);
        const stream = partial.replace(null, false, Gio.FileCreateFlags.NONE, null);
        new Shell.Screenshot().screenshot(false, stream, (screenshot, result) => {
            try {
                screenshot.screenshot_finish(result);
            } finally {
                stream.close(null);
            }
            partial.move(Gio.File.new_for_path(path), Gio.FileCopyFlags.OVERWRITE, null, null);
        });
    }

    /** A short message of the daemon, as `hud-text`. */
    Text(text, milliseconds) {
        gestoOverlay().handle({type: 'hud-text', text, milliseconds});
    }

    /**
     * Draws the longest line with Gesto's own overlay and returns how long the frames with new pieces took to paint,
     * until the GPU had finished them. Without `redirected` the line is painted piece by piece, to show what the
     * redirect costs; only this test can switch that. `effects` is "none", "arrow" or "glow" (arrow and glow): set
     * here, or the line would keep the effects of the last daemon.
     */
    FrameTimesAsync([redirected, effects], invocation) {
        this._stopMeasuring();
        const overlay = gestoOverlay();
        let index = 0;
        overlay._pointer = () => measuredPoint(index);
        overlay.handle({type: 'overlay-style', hud: {mode: 'screen', x: 500, y: 1000}, width: 4, color: 'accent'});
        overlay.handle({type: 'trail-effects', glow: effects === 'glow', arrow: effects !== 'none', arrowPercent: 100});
        overlay.handle({type: 'stroke-begin'});
        overlay.handle({type: 'hud-show'});
        if (!redirected)
            overlay._trail.offscreen_redirect = 0;

        const times = [];
        // The frames that had to place all bars again.
        const thinningTimes = [];
        let isThinned = false;
        // What the overlay itself took for the points of the next frame: placing and thinning happen outside the paint.
        let handling = 0;
        let isPending = false;
        let start = 0;
        let isFinished = true;
        const before = global.stage.connect('before-paint', () => {
            if (isPending)
                start = GLib.get_monotonic_time();
        });
        const after = global.stage.connect('after-paint', (stage, view) => {
            if (start === 0)
                return;
            try {
                view.get_framebuffer().finish();
            } catch (error) {
                isFinished = false;
            }
            const time = GLib.get_monotonic_time() - start + handling;
            handling = 0;
            times.push(time);
            if (isThinned)
                thinningTimes.push(time);
            isThinned = false;
            start = 0;
            isPending = false;
        });
        const timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 17, () => {
            if (index < MEASURED_PIECES) {
                const handlingStart = GLib.get_monotonic_time();
                for (let piece = 0; piece < PIECES_PER_FRAME; piece++) {
                    index += 1;
                    const before = overlay._line.count;
                    overlay.handle({type: 'trail-point'});
                    isThinned ||= overlay._line.count < before;
                }
                handling += GLib.get_monotonic_time() - handlingStart;
                isPending = true;
                return GLib.SOURCE_CONTINUE;
            }
            const pieces = overlay._trail?.get_children().length ?? 0;
            this._measuring = null;
            global.stage.disconnect(before);
            global.stage.disconnect(after);
            delete overlay._pointer;
            overlay.handle({type: 'hud-hide'});

            times.sort((a, b) => a - b);
            const at = percent => (times[Math.floor((times.length - 1) * percent / 100)] / 1000).toFixed(1);
            const thinning = thinningTimes.length === 0 ? 'none'
                : `${thinningTimes.length} max=${(Math.max(...thinningTimes) / 1000).toFixed(1)}`;
            const summary = `pieces=${pieces} frames=${times.length} p50=${at(50)} p95=${at(95)} p99=${at(99)} `
                + `max=${at(100)} thinning=${thinning} ms gpu-finished=${isFinished}`;
            invocation.return_value(new GLib.Variant('(s)', [summary]));
            return GLib.SOURCE_REMOVE;
        });
        this._measuring = {before, after, timer, overlay};
    }

    _stopMeasuring() {
        if (!this._measuring)
            return;
        const {before, after, timer, overlay} = this._measuring;
        this._measuring = null;
        global.stage.disconnect(before);
        global.stage.disconnect(after);
        GLib.source_remove(timer);
        delete overlay._pointer;
    }

    _stopSweep() {
        if (this._sweep)
            GLib.source_remove(this._sweep);
        this._sweep = 0;
    }
}
