// The line and the HUD of a stroke and the help bar, drawn by the shell because a Wayland window cannot place itself.
// The daemon says what and when with the same messages the agent gets under X11; the pointer is read here. Nothing is
// reactive, so every click reaches the window below. Where things go is computed in lib/logic/geometry.js.

import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import St from 'gi://St';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';

import {ArrowTrail, TrailPath, monitorAt, overlayOrigin} from './logic/geometry.js';
import {Retirement} from './logic/retirement.js';
import {UnredirectGuard} from './logic/unredirect.js';

/** As under X11: GNOME blue for the accent colour, 85 % opacity. */
const ACCENT = '3584E4';
const TRAIL_OPACITY = 217;
/** Half the base width of the arrow as a share of its length, as in the core. */
const ARROW_HALF_WIDTH = 0.65;
/** The look of the agent's windows under X11. */
const HUD_STYLE = 'background-color: rgba(30, 30, 30, 0.88); color: #ffffff; border-radius: 12px; padding: 10px 14px;';
const ARROWS_STYLE = 'font-size: 22pt; font-weight: bold; text-align: center;';
const LABEL_STYLE = 'font-size: 11pt; text-align: center;';
const HELP_TITLE_STYLE = 'font-weight: bold; margin-bottom: 6px;';
const HELP_ARROWS_STYLE = 'font-weight: bold; margin-right: 12px;';
/** Until the daemon sends one: both at the bottom center and a 4 px line in the accent colour. */
const DEFAULT_STYLE = {
    hud: {mode: 'screen', x: 500, y: 1000}, helpBar: {mode: 'screen', x: 500, y: 1000}, width: 4, color: 'accent',
};

export class Overlay {
    constructor({onError}) {
        this._onError = onError;
        this._style = DEFAULT_STYLE;
        this._path = new TrailPath();
        this._arrowPath = new ArrowTrail();
        /** Until the daemon tells: no arrow, as an older daemon would have it. */
        this._effects = {glow: false, arrow: false, arrowPercent: 100};
        /** The effects of the running stroke. */
        this._strokeEffects = this._effects;
        this._trail = null;
        this._segments = [];
        /** The bars of the end that moves with the arrow. */
        this._tail = [];
        this._arrow = null;
        /** Where the running stroke began, `null` without one. */
        this._start = null;
        this._hud = null;
        this._arrows = null;
        this._label = null;
        this._textTimer = 0;
        this._helpBar = null;
        this._helpTimer = 0;
        // Over a fullscreen window Mutter may hand the window to the screen directly and paint none of our actors.
        // While anything of ours is visible it must not, as the shell's own on-screen display does.
        this._unredirect = new UnredirectGuard({
            disable: () => Meta.disable_unredirect_for_display(global.display),
            enable: () => Meta.enable_unredirect_for_display(global.display),
        });
        // An actor is not destroyed in the loop iteration that built or changed it: the stage would still allocate it
        // for a layout it asked for, and Clutter and St complain about an actor outside the stage.
        this._frameHandler = 0;
        this._retireTimer = 0;
        this._retirement = new Retirement({
            hide: actor => actor.hide(),
            rename: actor => {
                actor.name = 'gesto-retired';
            },
            destroy: actor => actor.destroy(),
            watchFrame: () => {
                this._frameHandler = global.stage.connect('after-paint', () => {
                    this._guard(() => this._retirement.flush());
                });
            },
            stopWatching: () => {
                if (this._frameHandler !== 0)
                    global.stage.disconnect(this._frameHandler);
                this._frameHandler = 0;
            },
            startTimer: milliseconds => {
                this._retireTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, milliseconds, () => {
                    this._retireTimer = 0;
                    this._guard(() => this._retirement.flush());
                    return GLib.SOURCE_REMOVE;
                });
            },
            stopTimer: () => {
                if (this._retireTimer !== 0)
                    GLib.source_remove(this._retireTimer);
                this._retireTimer = 0;
            },
        });
    }

    handle(message) {
        this._guard(() => {
            if (message.type === 'overlay-style')
                this._style = message;
            else if (message.type === 'trail-effects')
                this._effects = message;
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
            else if (message.type === 'help-bar')
                this._showHelpBar(message);
            else if (message.type === 'help-bar-hide')
                this._removeHelpBar();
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
        this._strokeEffects = this._effects;
        this._path.begin(...this._start);
        this._arrowPath.begin(...this._start);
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
        this._unredirect.set('trail', true);
        this._addPoint();
    }

    _addPoint() {
        if (this._trail === null)
            return;
        if (this._strokeEffects.arrow) {
            this._addArrowPoint();
            return;
        }
        const scale = this._scale();
        const piece = this._path.add(...this._pointer(), this._style.width * scale);
        if (piece !== null)
            this._placeSegment(this._segments, piece.slot, piece);
    }

    /** The committed bars stay, the tail is drawn anew and the arrow moves to the pointer. */
    _addArrowPoint() {
        const scale = this._scale();
        const [x, y] = this._pointer();
        const step = this._arrowPath.add(x, y, this._style.width * scale, this._strokeEffects.arrowPercent / 100, scale);
        if (step === null)
            return;
        for (const piece of step.pieces)
            this._placeSegment(this._segments, piece.slot, piece);
        step.tail.forEach((piece, index) => this._placeSegment(this._tail, index, piece));
        for (let index = step.tail.length; index < this._tail.length; index += 1)
            this._tail[index].hide();
        this._placeArrow(step.arrow);
    }

    /** Puts `piece` into the bar `slot` of `bars`, which is made if it is missing. */
    _placeSegment(bars, slot, piece) {
        let segment = bars[slot];
        if (segment === undefined) {
            segment = new St.Widget();
            bars[slot] = segment;
            this._trail.add_child(segment);
        }
        // St scales the lengths of a style itself.
        segment.set_style(`background-color: #${this._color()}; border-radius: ${this._style.width / 2}px;`);
        segment.set_position(piece.x, piece.y);
        segment.set_size(piece.length, piece.height);
        segment.set_pivot_point(piece.pivotX, 0.5);
        segment.rotation_angle_z = piece.angle;
        segment.show();
    }

    _placeArrow(arrow) {
        if (arrow === null) {
            this._arrow?.hide();
            return;
        }
        if (this._arrow === null) {
            const color = this._color();
            this._arrow = new St.DrawingArea();
            this._arrow.connect('repaint', area => this._guard(() => paintArrow(area, color)));
            this._trail.add_child(this._arrow);
        }
        const height = 2 * arrow.length * ARROW_HALF_WIDTH;
        if (this._arrow.width !== arrow.length || this._arrow.height !== height) {
            this._arrow.set_size(arrow.length, height);
            this._arrow.queue_repaint();
        }
        this._arrow.set_position(arrow.x - arrow.length, arrow.y - height / 2);
        this._arrow.set_pivot_point(1, 0.5);
        this._arrow.rotation_angle_z = arrow.angle;
        // Above the bars that were added since.
        this._trail.set_child_above_sibling(this._arrow, null);
        this._arrow.show();
    }

    _color() {
        return this._style.color === 'accent' ? ACCENT : this._style.color;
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
        this._unredirect.set('hud', true);

        this._place(this._hud, this._style.hud, pointer ?? this._pointer());
    }

    /** `anchor` is the one of the style; `pointer` decides the monitor and where "at the pointer" is. */
    _place(actor, anchor, pointer) {
        const [, , width, height] = actor.get_preferred_size();
        const monitor = monitorAt(Main.layoutManager.monitors, ...pointer);
        const area = Main.layoutManager.getWorkAreaForMonitor(monitor);
        actor.set_position(...overlayOrigin(anchor, {width, height}, pointer, area, this._scale()));
    }

    /** What the gestures do in the app just switched to, at the pointer of now; it goes by itself. */
    _showHelpBar({title, seconds, rows}) {
        this._removeHelpBar();
        this._helpBar = new St.BoxLayout({name: 'gesto-help', vertical: true, style: HUD_STYLE});
        this._helpBar.add_child(new St.Label({text: title, style: HELP_TITLE_STYLE}));
        const layout = new Clutter.GridLayout({row_spacing: 2});
        const grid = new St.Widget({layout_manager: layout});
        rows.forEach(({arrows, label}, index) => {
            layout.attach(new St.Label({text: arrows, style: HELP_ARROWS_STYLE}), 0, index, 1, 1);
            layout.attach(new St.Label({text: label}), 1, index, 1, 1);
        });
        this._helpBar.add_child(grid);
        Main.uiGroup.add_child(this._helpBar);
        this._unredirect.set('help', true);
        this._place(this._helpBar, this._style.helpBar, this._pointer());
        this._helpTimer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, seconds * 1000, () => {
            this._helpTimer = 0;
            this._guard(() => this._removeHelpBar());
            return GLib.SOURCE_REMOVE;
        });
    }

    _removeHelpBar() {
        if (this._helpTimer !== 0)
            GLib.source_remove(this._helpTimer);
        this._helpTimer = 0;
        const helpBar = this._helpBar;
        this._helpBar = null;
        try {
            this._retirement.retire(helpBar);
        } finally {
            this._unredirect.set('help', false);
        }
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
        this._unredirect.set('hud', false);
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
        this._tail = [];
        this._arrow = null;
        try {
            // Takes its pieces with it.
            this._retirement.retire(trail);
        } finally {
            this._unredirect.set('trail', false);
        }
    }

    _removeAll() {
        try {
            this._start = null;
            this._stopTextTimer();
            this._removeTrail();
            this._removeHelpBar();
            const hud = this._hud;
            this._hud = null;
            this._arrows = null;
            this._label = null;
            this._retirement.retire(hud);
        } finally {
            try {
                // Nothing of ours may outlive the overlay, not even an actor that waits for its frame.
                this._retirement.clear();
            } finally {
                // Whatever failed above or in `clear()`, the screen is given back to Mutter.
                this._unredirect.reset();
            }
        }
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

/** The arrow points right: its tip is the middle of the right edge. `color` is `RRGGBB`. */
function paintArrow(area, color) {
    const [width, height] = area.get_surface_size();
    const context = area.get_context();
    const channel = index => parseInt(color.slice(index, index + 2), 16) / 255;
    context.setSourceRGB(channel(0), channel(2), channel(4));
    context.moveTo(width, height / 2);
    context.lineTo(0, 0);
    context.lineTo(0, height);
    context.closePath();
    context.fill();
    context.$dispose();
}
