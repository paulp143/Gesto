import {areReleased, areReleasedAfter, buttonIsPressed, fromState, matches, ALT, CONTROL, SHIFT, SUPER}
    from '../lib/logic/modifiers.js';
import {assert, assertEqual, test} from './harness.js';

const STATE = {shift: 1, capsLock: 2, control: 4, alt: 8, numLock: 16, super: 64, superVirtual: 1 << 26, button1: 256};
const ALT_L = 0xffe9;
const CONTROL_L = 0xffe3;
const LETTER_C = 0x63;

test('the state maps to the bits of the daemon', () => {
    assertEqual(fromState(STATE.shift), SHIFT, 'shift');
    assertEqual(fromState(STATE.control), CONTROL, 'control');
    assertEqual(fromState(STATE.alt), ALT, 'alt');
    assertEqual(fromState(STATE.super), SUPER, 'super');
    assertEqual(fromState(STATE.superVirtual), SUPER, 'virtual super');
});

test('the comparison is exact and ignores the lock keys', () => {
    assert(matches(STATE.alt, ALT), 'alt');
    assert(matches(STATE.alt | STATE.capsLock | STATE.numLock, ALT), 'alt with locks');
    assert(!matches(STATE.alt | STATE.shift, ALT), 'one too many');
    assert(!matches(STATE.alt, ALT | CONTROL), 'one too few');
    assert(!matches(0, ALT), 'nothing held');
});

test('a mouse button is seen and does not count as a modifier', () => {
    assert(buttonIsPressed(STATE.button1), 'button 1');
    assert(!buttonIsPressed(STATE.alt), 'no button');
    assertEqual(fromState(STATE.button1), 0, 'button as modifier');
});

test('released means that none of the wanted modifiers is held', () => {
    assert(areReleased(STATE.shift, ALT | CONTROL), 'another modifier does not count');
    assert(!areReleased(STATE.control, ALT | CONTROL), 'one is still held');
});

test('the state at a release may still hold the key that goes up', () => {
    assert(areReleasedAfter(STATE.alt, ALT_L, ALT), 'the released key does not count');
    assert(!areReleasedAfter(STATE.alt | STATE.control, ALT_L, ALT | CONTROL), 'control is still held');
    assert(areReleasedAfter(STATE.control, CONTROL_L, ALT | CONTROL), 'the last one');
    assert(!areReleasedAfter(STATE.alt, LETTER_C, ALT), 'another key releases nothing');
});
