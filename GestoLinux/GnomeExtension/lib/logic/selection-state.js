// The read of the highlighted text for the search menu: one at a time, the owner of the selection has a limited
// time, and what the daemon no longer wants is never sent. The text goes to the daemon, which has all the rules, and
// is neither kept nor logged here. No GNOME imports; lib/selection.js reads the selection and runs the timer.

import {cutToBytes} from './utf8-cut.js';
import {MAXIMUM_SELECTION_BYTES} from './wire.js';

/** How long the owner of the selection has to hand it over. */
export const READ_TIMEOUT_MILLISECONDS = 300;

export class SelectionState {
    /**
     * `effects`: `read(answer(text))`, which asks the PRIMARY selection and calls `answer` later, `startTimer(
     * milliseconds, expired())`, `stopTimer()` and `send(message)`.
     */
    constructor(effects) {
        this._effects = effects;
        /** The read that may still answer: `{id}`. */
        this._pending = null;
    }

    /** The daemon's messages: a request to read, and what ends a running one. */
    handle(message) {
        if (message.type === 'selection-read')
            this._read(message.id);
        else if (message.type === 'search-menu-hide' || message.type === 'stroke-begin')
            this.clear();
    }

    /** The daemon is gone, or the extension is disabled: a late answer goes nowhere. */
    clear() {
        this._pending = null;
        this._effects.stopTimer();
    }

    _read(id) {
        this.clear();
        const pending = {id};
        this._pending = pending;
        this._effects.startTimer(READ_TIMEOUT_MILLISECONDS, () => this._finish(pending, null));
        this._effects.read(text => this._finish(pending, text));
    }

    _finish(pending, text) {
        if (pending !== this._pending)
            return;
        this.clear();
        const cut = cutToBytes(text ?? '', MAXIMUM_SELECTION_BYTES);
        this._effects.send(cut === ''
            ? {type: 'selection-none', id: pending.id}
            : {type: 'selection', id: pending.id, text: cut});
    }
}
