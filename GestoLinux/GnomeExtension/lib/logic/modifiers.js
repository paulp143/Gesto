// Which modifiers of a trigger are held, from the modifier state the compositor reports. No GNOME imports: gjs runs
// the tests without a shell. The bit values of Clutter.ModifierType are written out for that reason.

/** The bits of the wire protocol (PointerModifiers of the daemon). */
export const SHIFT = 1;
export const CONTROL = 2;
export const ALT = 4;
export const SUPER = 8;

const STATE_BITS = [
    [1 << 0, SHIFT],
    [1 << 2, CONTROL],
    [1 << 3, ALT],
    [1 << 6, SUPER],
    [1 << 26, SUPER],
];
/** Clutter.ModifierType.BUTTON1_MASK to BUTTON5_MASK. */
const BUTTONS = 0x1f00;

/** Left and right keysyms of every modifier; Meta is what Alt gives together with Shift. */
const KEY_SYMBOLS = new Map([
    [0xffe1, SHIFT], [0xffe2, SHIFT],
    [0xffe3, CONTROL], [0xffe4, CONTROL],
    [0xffe7, ALT], [0xffe8, ALT], [0xffe9, ALT], [0xffea, ALT],
    [0xffeb, SUPER], [0xffec, SUPER],
]);

/** The held modifiers as wire bits; Caps Lock, Num Lock and the mouse buttons are left out. */
export function fromState(state) {
    return STATE_BITS.reduce((mask, [bit, modifier]) => (state & bit) !== 0 ? mask | modifier : mask, 0);
}

/** Exactly the wanted modifiers, no more and no fewer. */
export function matches(state, wanted) {
    return fromState(state) === wanted;
}

export function buttonIsPressed(state) {
    return (state & BUTTONS) !== 0;
}

/** Whether none of the wanted modifiers is held any more. */
export function areReleased(state, wanted) {
    return (fromState(state) & wanted) === 0;
}

/** The held wire bits at the release of `keySymbol`: the state of that moment may still hold the key that goes up. */
export function releasedKeyFrom(state, keySymbol) {
    return fromState(state) & ~(KEY_SYMBOLS.get(keySymbol) ?? 0);
}

/** `areReleased` at the release of `keySymbol`. */
export function areReleasedAfter(state, keySymbol, wanted) {
    return (releasedKeyFrom(state, keySymbol) & wanted) === 0;
}
