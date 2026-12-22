// When the extension holds the keyboard and pointer grab, and above all when it gives it back: a grab that stays
// locks the user out of the desktop. No GNOME imports; lib/trigger.js does what this asks for.

import {areReleased, areReleasedAfter} from './modifiers.js';

/** The longest the grab is ever held. */
export const MAXIMUM_GRAB_MILLISECONDS = 10000;

export class TriggerState {
    /**
     * `effects`: `grab()` (false if it did not work), `release()`, `startTimer(milliseconds)`, `stopTimer()` and
     * `send(message)`.
     */
    constructor(effects) {
        this._effects = effects;
        this._wait = null;
    }

    get holdsGrab() {
        return this._wait !== null;
    }

    /** The daemon's `modifiers-wait`: answered at once, or at the release, which only a grab gets to see. */
    wait(id, mask, state) {
        this._end();
        if (areReleased(state, mask)) {
            this._effects.send({type: 'modifiers-released', id});
            return;
        }
        this._begin({id, mask});
    }

    cancelWait(id) {
        if (this._wait?.id === id)
            this._end();
    }

    keyReleased(state, keySymbol) {
        if (this._wait !== null && areReleasedAfter(state, keySymbol, this._wait.mask))
            this._answer();
    }

    /** Any other event at the grab: a release that was missed shows in its state. */
    moved(state) {
        if (this._wait !== null && areReleased(state, this._wait.mask))
            this._answer();
    }

    /** The timer ran out: the grab goes, and nothing is reported. */
    expired() {
        this._end();
    }

    /** No connection, a pause, disable() or an error: the grab goes, and nothing is reported. */
    reset() {
        this._end();
    }

    _answer() {
        const {id} = this._wait;
        this._end();
        this._effects.send({type: 'modifiers-released', id});
    }

    _begin(wait) {
        if (!this._effects.grab())
            return;
        this._wait = wait;
        try {
            this._effects.startTimer(MAXIMUM_GRAB_MILLISECONDS);
        } catch (error) {
            // Never a grab without its limit.
            this._end();
            throw error;
        }
    }

    _end() {
        if (this._wait === null)
            return;
        this._wait = null;
        try {
            this._effects.release();
        } finally {
            this._effects.stopTimer();
        }
    }
}
