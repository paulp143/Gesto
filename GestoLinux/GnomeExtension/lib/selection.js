// Reads the highlighted text for the search menu, only when the daemon asks for it. Only the PRIMARY selection is
// read, never the clipboard. The text goes to the daemon, which has all the rules, and is neither kept nor logged
// here. What is read when and for how long is decided in lib/logic/selection-state.js.

import GLib from 'gi://GLib';
import St from 'gi://St';

import {SelectionState} from './logic/selection-state.js';

export class SelectionReader {
    /** `send(message)` sends to the daemon over the main connection. */
    constructor({send, onError}) {
        this._onError = onError;
        this._timer = 0;
        this._state = new SelectionState({
            read: answer => St.Clipboard.get_default().get_text(St.ClipboardType.PRIMARY,
                (_clipboard, text) => this._guard(() => answer(text))),
            startTimer: (milliseconds, expired) => {
                this._timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, milliseconds, () => {
                    this._timer = 0;
                    this._guard(expired);
                    return GLib.SOURCE_REMOVE;
                });
            },
            stopTimer: () => {
                if (this._timer !== 0)
                    GLib.source_remove(this._timer);
                this._timer = 0;
            },
            send,
        });
    }

    /** The daemon's messages: a request to read, and what ends a running one. */
    handle(message) {
        this._guard(() => this._state.handle(message));
    }

    /** The daemon is gone, or the extension is disabled: a late answer goes nowhere. */
    clear() {
        this._guard(() => this._state.clear());
    }

    _guard(body) {
        try {
            body();
        } catch (error) {
            this._onError(error);
        }
    }
}
