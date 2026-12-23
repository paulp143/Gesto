// What the extension watches for the trigger, when it holds the keyboard and pointer grab, and above all when it
// gives it back: a grab that stays locks the user out of the desktop. No GNOME imports; lib/trigger.js does what
// this asks for.
//
// Three things use the grab, never two at once: the wait for the release of a button trigger's modifiers, the
// stroke of a key alone, and the stroke of modifiers alone.

import {areReleased, areReleasedAfter, buttonIsPressed, fromState, matches, releasedKeyFrom} from './modifiers.js';

/** The longest the grab is ever held. */
export const MAXIMUM_GRAB_MILLISECONDS = 10000;
/** How long the own key stays unbound while it is played back. */
export const REPLAY_MILLISECONDS = 20;
/** With modifiers alone, a stroke starts after this much movement. */
export const START_DISTANCE = 8;
/** An xkb keycode is the evdev code plus this. */
export const XKB_OFFSET = 8;
/**
 * The action mode of the keyboard grab while a wait for a release holds it. A mode of its own, one bit away from the
 * bits of Shell.ActionMode (NORMAL to POPUP are bits 0 to 7 in GNOME 46): a binding that is allowed for every mode
 * passes, such as the switch to a text console, the window switcher (bound for NORMAL) stays filtered, and the own
 * binding is allowed for this mode too, so its second press is not lost while the modifiers are still held. The
 * stroke keeps Shell.ActionMode.NONE.
 */
export const WAIT_ACTION_MODE = 1 << 20;

const NOTHING = Object.freeze({kind: 'none', code: 0, mask: 0});

export class TriggerState {
    /**
     * `effects`: `grab(isStroke)` (false if it did not work), `release()`, `startTimer(milliseconds)`, `stopTimer()`,
     * `bind(code, mask)` (false if the key is taken), `unbind()`, `track()`, `untrack()`, `playKey(code, missing)`,
     * `startRebindTimer(milliseconds)`, `stopRebindTimer()`, `modifierState()`, `isModal()` and `send(message)`.
     */
    constructor(effects) {
        this._effects = effects;
        this._watch = NOTHING;
        /** The user of the grab: `null`, `{id, mask}` of a wait, or `{isStroke: true}`. */
        this._grab = null;
        this._start = null;
        /** From a replay until its rebind timer: the played key has not passed the compositor yet. */
        this._isReplaying = false;
        /** `{id, mask}` of a wait that came during a replay, or `null`. */
        this._deferredWait = null;
        /** After the limit ran out: the modifiers must come up before they start another stroke. */
        this._isBlocked = false;
    }

    get holdsGrab() {
        return this._grab !== null;
    }

    /** The daemon's `trigger-watch`. */
    watch(kind, code, mask) {
        this._stopWatching();
        if (kind === 'key') {
            this._watch = {kind, code, mask};
            this._bind();
        } else if (kind === 'modifiers') {
            this._watch = {kind, code, mask};
            this._effects.track();
        }
    }

    /** The daemon's `trigger-replay`: the key was only tapped, so the app gets it after all. */
    replay() {
        if (this._watch.kind !== 'key' || this._grab !== null)
            return;
        // The modifiers that came up before the key is played are pressed virtually around it.
        const missing = this._watch.mask & ~fromState(this._effects.modifierState());
        this._effects.unbind();
        try {
            this._effects.playKey(this._watch.code, missing);
        } finally {
            // Bound again later: in the same tick the played key would fire its own binding.
            this._isReplaying = true;
            this._effects.startRebindTimer(REPLAY_MILLISECONDS);
        }
    }

    /** The replay is through: the key is bound again, and a wait that came meanwhile starts now. */
    rebind() {
        this._isReplaying = false;
        if (this._watch.kind === 'key')
            this._bind();
        const deferred = this._deferredWait;
        this._deferredWait = null;
        if (deferred !== null)
            this.wait(deferred.id, deferred.mask, this._effects.modifierState());
    }

    /** The bound key was pressed. */
    activated() {
        if (this._watch.kind !== 'key' || this._grab?.isStroke)
            return;
        this._end();
        // With a mouse button held the pointer belongs to the app's drag: no grab, and the key is played back as a
        // tap is. Mutter counts the held keys of the seat and may drop that second press of a key still held.
        if (buttonIsPressed(this._effects.modifierState()))
            this.replay();
        else
            this._startStroke();
    }

    /**
     * A key press at the grab of a wait; `keyCode` is the xkb keycode. The bound key pressed again while its
     * modifiers are still held starts the next stroke, also where the shell filters the binding for the grab.
     */
    keyPressed(state, keyCode) {
        if (this._watch.kind !== 'key' || this._grab === null || this._grab.isStroke)
            return;
        if (keyCode === this._watch.code + XKB_OFFSET && matches(state, this._watch.mask))
            this.activated();
    }

    /** A movement while nothing is grabbed, watched only for modifiers alone. */
    pointerMoved(x, y, state) {
        if (this._watch.kind !== 'modifiers' || this._grab !== null)
            return;
        if (!matches(state, this._watch.mask)) {
            this._start = null;
            this._isBlocked = false;
            return;
        }
        // Over a modal of the shell (the window switcher, the overview, a menu) the held keys belong to it: a grab of
        // our own would swallow their release. They have to come up once before a stroke starts, as for a key alone,
        // whose binding only works in the normal mode.
        if (this._effects.isModal())
            this._isBlocked = true;
        if (buttonIsPressed(state) || this._isBlocked) {
            this._start = null;
            return;
        }
        if (this._start === null) {
            this._start = [x, y];
            return;
        }
        if (Math.hypot(x - this._start[0], y - this._start[1]) <= START_DISTANCE)
            return;
        this._start = null;
        this._startStroke();
        // Released before the grab: no event for that will arrive.
        if (this._grab !== null)
            this.movedInGrab(this._effects.modifierState());
    }

    /** The daemon's `modifiers-wait`: answered at once, or at the release, which only a grab gets to see. */
    wait(id, mask, state) {
        // A stroke keeps its grab; the daemon asks only after the stroke ended.
        if (this._grab?.isStroke)
            return;
        this._end();
        // The played key is still on its way. A grab now would get it instead of the app, and its press would start
        // the next stroke, which plays it back again, without an end.
        if (this._isReplaying) {
            this._deferredWait = {id, mask};
            return;
        }
        if (areReleased(state, mask)) {
            this._effects.send({type: 'modifiers-released', id});
            return;
        }
        this._begin({id, mask});
    }

    cancelWait(id) {
        if (this._deferredWait?.id === id)
            this._deferredWait = null;
        if (this._grab !== null && this._grab.id === id)
            this._end();
    }

    /** A key release at the grab; `keyCode` is the xkb keycode. */
    keyReleased(state, keySymbol, keyCode) {
        if (this._grab === null)
            return;
        if (!this._grab.isStroke) {
            if (areReleasedAfter(state, keySymbol, this._grab.mask))
                this._answer();
        } else if (this._watch.kind === 'key') {
            if (keyCode === this._watch.code + XKB_OFFSET)
                this._endStroke();
        } else if (!this._holdsAll(releasedKeyFrom(state, keySymbol))) {
            this._endStroke();
        }
    }

    /** Any other event at the grab: a release that was missed shows in its state. */
    movedInGrab(state) {
        if (this._grab === null)
            return;
        if (!this._grab.isStroke) {
            if (areReleased(state, this._grab.mask))
                this._answer();
        } else if (this._watch.kind === 'modifiers' && !this._holdsAll(fromState(state))) {
            this._endStroke();
        }
    }

    /** The limit ran out: the grab goes, and nothing is reported. The daemon has its own limit for the stroke. */
    expired() {
        if (this._grab?.isStroke)
            this._isBlocked = true;
        this._end();
    }

    /**
     * Something failed: grab, binding and watch go, and the daemon hears that the trigger does not work, so it falls
     * back to the right button instead of waiting for a trigger that never comes. Also when nothing was watched: a
     * failed answer may have left a wait of the daemon open, which the daemon then drops.
     */
    failed() {
        this.reset();
        this._effects.send({type: 'trigger-unavailable'});
    }

    /** No connection or disable(): grab, binding and watch go, and nothing is reported. */
    reset() {
        this._deferredWait = null;
        this._stopWatching();
        // Also when the watch ended during a replay and its timer ran on for the deferred wait.
        this._isReplaying = false;
        this._effects.stopRebindTimer();
        this._end();
    }

    _holdsAll(held) {
        return (held & this._watch.mask) === this._watch.mask;
    }

    _bind() {
        if (this._effects.bind(this._watch.code, this._watch.mask))
            return;
        this._watch = NOTHING;
        this._effects.send({type: 'trigger-unavailable'});
    }

    _stopWatching() {
        const {kind} = this._watch;
        this._watch = NOTHING;
        this._start = null;
        this._isBlocked = false;
        if (this._grab?.isStroke)
            this._end();
        if (kind === 'key') {
            // With a deferred wait the timer runs on: it starts that wait once the played key is through.
            if (this._deferredWait === null) {
                this._isReplaying = false;
                this._effects.stopRebindTimer();
            }
            this._effects.unbind();
        } else if (kind === 'modifiers') {
            this._effects.untrack();
        }
    }

    _startStroke() {
        if (this._begin({isStroke: true}))
            this._effects.send({type: 'trigger-down'});
    }

    _endStroke() {
        this._end();
        this._effects.send({type: 'trigger-up'});
    }

    _answer() {
        const {id} = this._grab;
        this._end();
        this._effects.send({type: 'modifiers-released', id});
    }

    _begin(use) {
        if (!this._effects.grab(use.isStroke === true))
            return false;
        this._grab = use;
        try {
            this._effects.startTimer(MAXIMUM_GRAB_MILLISECONDS);
        } catch (error) {
            // Never a grab without its limit.
            this._end();
            throw error;
        }
        return true;
    }

    _end() {
        if (this._grab === null)
            return;
        this._grab = null;
        try {
            this._effects.release();
        } finally {
            this._effects.stopTimer();
        }
    }
}
