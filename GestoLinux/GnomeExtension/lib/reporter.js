// Tells the daemon which window has the focus and which keyboard layout is active. Signals only, no timers. It reads
// the identifiers of a window and never its title.

import Meta from 'gi://Meta';

import {getInputSourceManager} from 'resource:///org/gnome/shell/ui/status/keyboard.js';

import {ReportFilter} from './logic/focus.js';

export class Reporter {
    /** `send(message)` sends to the daemon and may drop the message without a connection. */
    constructor({send, onError}) {
        this._send = send;
        this._onError = onError;
        this._filter = new ReportFilter();
        this._sources = null;
        this._window = null;
        this._windowSignal = 0;
        this._focusSignal = 0;
        this._sourceSignal = 0;
    }

    enable() {
        this._sources = getInputSourceManager();
        this._focusSignal = global.display.connect('notify::focus-window',
            () => this._guard(() => this._followFocus()));
        this._sourceSignal = this._sources.connect('current-source-changed',
            () => this._guard(() => this._reportLayout()));
        this._followFocus();
        this._reportLayout();
    }

    disable() {
        this._unfollow();
        if (this._focusSignal !== 0)
            global.display.disconnect(this._focusSignal);
        if (this._sourceSignal !== 0)
            this._sources.disconnect(this._sourceSignal);
        this._focusSignal = 0;
        this._sourceSignal = 0;
        this._sources = null;
    }

    /** A new connection knows nothing: everything is sent again. */
    reconnected() {
        this._guard(() => {
            this._filter.reset();
            this._reportFocus();
            this._reportLayout();
        });
    }

    _followFocus() {
        this._unfollow();
        this._window = global.display.focus_window;
        // Some apps name their window only after it got the focus.
        if (this._window !== null) {
            this._windowSignal = this._window.connect('notify::wm-class',
                () => this._guard(() => this._reportFocus()));
        }
        this._reportFocus();
    }

    _unfollow() {
        if (this._windowSignal !== 0)
            this._window.disconnect(this._windowSignal);
        this._windowSignal = 0;
        this._window = null;
    }

    _reportFocus() {
        const window = this._window;
        const message = this._filter.focus(window === null ? null : {
            id: window.get_stable_sequence(),
            normal: window.get_window_type() === Meta.WindowType.NORMAL && window.get_transient_for() === null,
            wmClass: window.get_wm_class(),
            instance: window.get_wm_class_instance(),
            sandboxId: window.get_sandboxed_app_id(),
            gtkAppId: window.get_gtk_application_id(),
        });
        if (message !== null)
            this._send(message);
    }

    _reportLayout() {
        const message = this._filter.layout(this._sources?.currentSource?.xkbId ?? null);
        if (message !== null)
            this._send(message);
    }

    _guard(body) {
        try {
            body();
        } catch (error) {
            this._onError(error);
        }
    }
}
