// Playing back a tapped trigger key with its modifiers (issue #282). The user may have let go of the modifiers before
// the key is played, and the app would then get the bare key: with Delete or Enter that does harm. So the modifiers
// that are no longer held are pressed virtually around the key and released again; a modifier that is still held is
// left alone. No virtual key stays down, whatever fails. No GNOME imports.

import {ALT, CONTROL, SHIFT, SUPER} from './modifiers.js';

/** The evdev code of the left key of each modifier. */
const MODIFIER_KEYS = [[CONTROL, 29], [SHIFT, 42], [ALT, 56], [SUPER, 125]];

/**
 * Plays `code` with the modifiers of `missing` (mask bits of modifiers.js). `key(code, isPressed)` sends one virtual
 * key event.
 */
export function playWithModifiers(code, missing, key) {
    const down = [];
    let failure = null;
    try {
        for (const [bit, modifier] of MODIFIER_KEYS) {
            if ((missing & bit) !== 0) {
                down.push(modifier);
                key(modifier, true);
            }
        }
        down.push(code);
        key(code, true);
    } finally {
        // In reverse, and each on its own: a release that fails does not keep the others down. Also for a key whose
        // press failed: a release of a key that is up changes nothing.
        for (const pressed of down.reverse()) {
            try {
                key(pressed, false);
            } catch (error) {
                failure ??= error;
            }
        }
    }
    if (failure !== null)
        throw failure;
}
