// The line and the HUD of a stroke, drawn by the shell because a Wayland window cannot place itself. The daemon says
// what and when with the same messages the agent gets under X11; the pointer is read here. Nothing is reactive, so
// every click reaches the window below. Where things go is computed in lib/logic/geometry.js.

import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import St from 'gi://St';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';

import {TrailPath, monitorAt, overlayOrigin} from './logic/geometry.js';

/** As under X11: GNOME blue for the accent colour, 85 % opacity. */
const ACCENT = '3584E4';
const TRAIL_OPACITY = 217;
/** The look of the agent's windows under X11. */
const HUD_STYLE = 'background-color: rgba(30, 30, 30, 0.88); color: #ffffff; border-radius: 12px; padding: 10px 14px;';
const ARROWS_STYLE = 'font-size: 22pt; font-weight: bold; text-align: center;';
const LABEL_STYLE = 'font-size: 11pt; text-align: center;';
/** Until the daemon sends one: bottom center and a 4 px line in the accent colour. */
const DEFAULT_STYLE = {hud: {mode: 'screen', x: 500, y: 1000}, width: 4, color: 'accent'};

export class Overlay {
    constructor({onError}) {
        this._onError = onError;
        this._style = DEFAULT_STYLE;
        this._path = new TrailPath();
        this._trail = null;
        this._segments = [];
        /** Where the running stroke began, `null` without one. */
        this._start = null;
        this._hud = null;
        this._arrows = null;
        this._label = null;
        this._textTimer = 0;
    }

    handle(message) {
        this._guard(() => {
            if (message.type === 'overlay-style')
                this._style = message;
            else if (message.type === 'stroke-begin')
                this._beginStroke();
            else if (message.type === 'trail-point')
                this._addPoint();
            else if (message.type === 'hud-show')
                this._showTrail();
            else if (message.type === 'hud-update')
                this._showHud(message.arrows, message.label, this._start);
            else if (message.type === 'hud-hide')
                this._endStroke();
            else if (message.type === 'hud-text')
                this._showText(message.text, message.milliseconds);
        });
    }

    /** The daemon is gone, or the extension is disabled: nothing stays on screen. */
    clear() {
        this._guard(() => this._removeAll());
    }

    _beginStroke() {
        this._removeTrail();
        this._hideHud();
        this._start = this._pointer();
        this._path.begin(...this._start);
    }

    /** The stroke is visible from here on; the line so far goes from its start to the pointer. */
    _showTrail() {
        if (this._start === null || this._trail !== null)
            return;
        this._trail = new Clutter.Actor({
            name: 'gesto-trail', opacity: TRAIL_OPACITY,
            // Painted as one picture, or the pieces would add up their transparency where they meet.
            offscreen_redirect: Clutter.OffscreenRedirect.AUTOMATIC_FOR_OPACITY,
        });
        Main.uiGroup.add_child(this._trail);
        this._addPoint();
    }

    _addPoint() {
        if (this._trail === null)
            return;
        const scale = this._scale();
        const piece = this._path.add(...this._pointer(), this._style.width * scale);
        if (piece === null)
            return;
        let segment = this._segments[piece.slot];
        if (segment === undefined) {
            segment = new St.Widget();
            this._segments[piece.slot] = segment;
            this._trail.add_child(segment);
        }
        const color = this._style.color === 'accent' ? ACCENT : this._style.color;
        // St scales the lengths of a style itself.
        segment.set_style(`background-color: #${color}; border-radius: ${this._style.width / 2}px;`);
        segment.set_position(piece.x, piece.y);
        segment.set_size(piece.length, piece.height);
        segment.set_pivot_point(piece.pivotX, 0.5);
        segment.rotation_angle_z = piece.angle;
    }

    _showHud(arrows, label, pointer) {
        if (this._hud === null) {
            this._hud = new St.BoxLayout({name: 'gesto-hud', vertical: true, style: HUD_STYLE});
            this._arrows = new St.Label({style: ARROWS_STYLE});
            this._label = new St.Label({style: LABEL_STYLE});
            this._hud.add_child(this._arrows);
            this._hud.add_child(this._label);
            Main.uiGroup.add_child(this._hud);
        }
        this._stopTextTimer();
        this._arrows.text = arrows;
        this._label.text = label;
        this._label.visible = label !== '';
        // Above the line, which may have been added after the HUD of the last stroke.
        Main.uiGroup.set_child_above_sibling(this._hud, null);
        this._hud.show();

        const [, , width, height] = this._hud.get_preferred_size();
        const at = pointer ?? this._pointer();
        const monitor = monitorAt(Main.layoutManager.monitors, ...at);
        const area = Main.layoutManager.getWorkAreaForMonitor(monitor);
        this._hud.set_position(...overlayOrigin(this._style.hud, {width, height}, at, area, this._scale()));
    }

    /** A short message outside a stroke, at the pointer of now, which goes by itself. */
    _showText(text, milliseconds) {
        this._showHud(text, '', null);
        this._textTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, milliseconds, () => {
            this._textTimer = 0;
            this._guard(() => this._hideHud());
            return GLib.SOURCE_REMOVE;
        });
    }

    _endStroke() {
        this._start = null;
        this._removeTrail();
        this._hideHud();
    }

    _hideHud() {
        this._stopTextTimer();
        this._hud?.hide();
    }

    _stopTextTimer() {
        if (this._textTimer !== 0)
            GLib.source_remove(this._textTimer);
        this._textTimer = 0;
    }

    _removeTrail() {
        const trail = this._trail;
        this._trail = null;
        this._segments = [];
        // Takes its pieces with it.
        trail?.destroy();
    }

    _removeAll() {
        this._start = null;
        this._stopTextTimer();
        this._removeTrail();
        const hud = this._hud;
        this._hud = null;
        this._arrows = null;
        this._label = null;
        hud?.destroy();
    }

    _pointer() {
        const [x, y] = global.get_pointer();
        return [x, y];
    }

    _scale() {
        return St.ThemeContext.get_for_stage(global.stage).scale_factor;
    }

    /** No error may reach the shell, and none may leave something on screen. */
    _guard(body) {
        try {
            body();
        } catch (error) {
            this._onError(error);
            try {
                this._removeAll();
            } catch (secondError) {
                this._onError(secondError);
            }
        }
    }
}
