// Reads the highlighted text for the search menu, only when the daemon asks for it. Only the PRIMARY selection is
// read, never the clipboard. The text goes to the daemon, which has all the rules, and is neither kept nor logged
// here.

import GLib from 'gi://GLib';
import St from 'gi://St';

import {cutToBytes} from './logic/utf8-cut.js';
import {MAXIMUM_SELECTION_BYTES} from './logic/wire.js';

/** How long the owner of the selection has to hand it over. */
const READ_TIMEOUT_MILLISECONDS = 300;

export class SelectionReader {
    /** `send(message)` sends to the daemon over the main connection. */
    constructor({send, onError}) {
        this._send = send;
        this._onError = onError;
        /** The read that may still answer: `{id}`. */
        this._pending = null;
        this._timer = 0;
    }

    /** The daemon's messages: a request to read, and what ends a running one. */
    handle(message) {
        this._guard(() => {
            if (message.type === 'selection-read')
                this._read(message.id);
            else if (message.type === 'search-menu-hide' || message.type === 'stroke-begin')
                this._cancel();
        });
    }

    /** The daemon is gone, or the extension is disabled: a late answer goes nowhere. */
    clear() {
        this._guard(() => this._cancel());
    }

    _read(id) {
        this._cancel();
        const pending = {id};
        this._pending = pending;
        this._timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, READ_TIMEOUT_MILLISECONDS, () => {
            this._timer = 0;
            this._guard(() => this._finish(pending, null));
            return GLib.SOURCE_REMOVE;
        });
        St.Clipboard.get_default().get_text(St.ClipboardType.PRIMARY,
            (_clipboard, text) => this._guard(() => this._finish(pending, text)));
    }

    _finish(pending, text) {
        if (pending !== this._pending)
            return;
        this._cancel();
        const cut = cutToBytes(text ?? '', MAXIMUM_SELECTION_BYTES);
        this._send(cut === ''
            ? {type: 'selection-none', id: pending.id}
            : {type: 'selection', id: pending.id, text: cut});
    }

    _cancel() {
        this._pending = null;
        if (this._timer !== 0)
            GLib.source_remove(this._timer);
        this._timer = 0;
    }

    _guard(body) {
        try {
            body();
        } catch (error) {
            this._onError(error);
        }
    }
}
