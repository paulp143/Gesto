// Over a fullscreen window Mutter may skip the compositing and hand the window to the screen directly (unredirect).
// Actors above it, such as the line and the HUD, are then not painted. While anything of Gesto is visible,
// unredirecting is switched off, exactly once when something becomes visible and exactly once when nothing is. No
// GNOME imports; lib/overlay.js does the switching.

export class UnredirectGuard {
    /** `effects`: `disable()` and `enable()` of the unredirect of the display. */
    constructor(effects) {
        this._effects = effects;
        /** What is visible now, by name: `trail`, `hud`, `help`. */
        this._visible = new Set();
        this._isDisabled = false;
    }

    /** `name` became visible or hidden. */
    set(name, isVisible) {
        if (isVisible)
            this._visible.add(name);
        else
            this._visible.delete(name);
        this._apply();
    }

    /** Nothing is visible any more, whatever happened before. */
    reset() {
        this._visible.clear();
        this._apply();
    }

    _apply() {
        const wanted = this._visible.size > 0;
        if (wanted === this._isDisabled)
            return;
        if (wanted) {
            // Marked only once it worked, so a failure leaves nothing to undo.
            this._effects.disable();
            this._isDisabled = true;
        } else {
            // Marked first: whatever enable() does, it is not asked a second time.
            this._isDisabled = false;
            this._effects.enable();
        }
    }
}
