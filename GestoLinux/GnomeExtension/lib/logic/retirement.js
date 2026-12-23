// Actors that leave the screen are not destroyed at once. An actor that gets a child or a new size asks for a new
// layout, which the stage carries out before the next frame. If the actor is destroyed before that, the stage allocates
// it after it left: Clutter warns "Spurious clutter_actor_allocate called for actor ... which isn't a descendent of the
// stage" and St reports "st_widget_get_theme_node called on the widget ... which is not in the stage". So an actor
// that goes is hidden and renamed at once, and destroyed once a frame was painted, or after a short time if no frame
// comes. No GNOME imports; lib/overlay.js does what this asks for.

/** The longest an actor waits for a frame before it is destroyed anyway. */
export const RETIREMENT_MILLISECONDS = 100;

export class Retirement {
    /**
     * `effects`: `hide(actor)`, `rename(actor)` (a name nothing looks for), `destroy(actor)`, `watchFrame()` (calls
     * `framePainted()` once, after the next frame), `stopWatching()`, `startTimer(milliseconds)` (calls `expired()`
     * once) and `stopTimer()`.
     */
    constructor(effects) {
        this._effects = effects;
        this._actors = [];
        this._isWaiting = false;
    }

    /** `actor` goes: out of sight now, destroyed after the next frame. Safe to call again for the same one. */
    retire(actor) {
        if (actor === null || actor === undefined || this._actors.includes(actor))
            return;
        this._effects.hide(actor);
        this._effects.rename(actor);
        this._actors.push(actor);
        if (this._isWaiting)
            return;
        this._isWaiting = true;
        this._effects.watchFrame();
        this._effects.startTimer(RETIREMENT_MILLISECONDS);
    }

    /** A frame was painted, or the time ran out: what waited can go. */
    flush() {
        const actors = this._actors;
        this._actors = [];
        this._stopWaiting();
        let failure = null;
        for (const actor of actors) {
            try {
                this._effects.destroy(actor);
            } catch (error) {
                // The others are still destroyed; the first error is passed on.
                failure ??= error;
            }
        }
        if (failure !== null)
            throw failure;
    }

    /** Nothing waits any more, and no frame watch or timer stays. For the end of the overlay. */
    clear() {
        this.flush();
    }

    get count() {
        return this._actors.length;
    }

    _stopWaiting() {
        if (!this._isWaiting)
            return;
        this._isWaiting = false;
        this._effects.stopWatching();
        this._effects.stopTimer();
    }
}
