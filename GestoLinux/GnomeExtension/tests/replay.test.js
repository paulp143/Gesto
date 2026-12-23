// A tapped trigger key is played back with the modifiers that are no longer held, and no virtual key stays down.

import {ALT, CONTROL, SHIFT} from '../lib/logic/modifiers.js';
import {playWithModifiers} from '../lib/logic/replay.js';
import {assert, assertEqual, test} from './harness.js';

const K = 37;

function recorder({failsAt = null} = {}) {
    const events = [];
    const down = new Set();
    const key = (code, isPressed) => {
        if (failsAt !== null && failsAt.code === code && failsAt.isPressed === isPressed)
            throw new Error('no key');
        events.push(`${code}${isPressed ? '+' : '-'}`);
        if (isPressed)
            down.add(code);
        else
            down.delete(code);
    };
    return {events, down, key};
}

test('with every modifier still held only the key is played', () => {
    const world = recorder();
    playWithModifiers(K, 0, world.key);
    assertEqual(world.events, ['37+', '37-'], 'events');
});

test('modifiers that were let go first are pressed around the key and released in reverse', () => {
    const world = recorder();
    playWithModifiers(K, CONTROL | SHIFT | ALT, world.key);
    assertEqual(world.events, ['29+', '42+', '56+', '37+', '37-', '56-', '42-', '29-'], 'events');
});

test('only the missing modifier is pressed, the held one is left alone', () => {
    const world = recorder();
    playWithModifiers(K, SHIFT, world.key);
    assertEqual(world.events, ['42+', '37+', '37-', '42-'], 'events');
});

for (const [name, failsAt] of [
    ['the press of a modifier', {code: 42, isPressed: true}],
    ['the press of the key', {code: K, isPressed: true}],
    ['the release of the key', {code: K, isPressed: false}],
    ['the release of a modifier', {code: 42, isPressed: false}],
]) {
    test(`a failure at ${name} leaves no virtual modifier down and is passed on`, () => {
        const world = recorder({failsAt});
        let failed = false;
        try {
            playWithModifiers(K, CONTROL | SHIFT, world.key);
        } catch (error) {
            failed = true;
        }
        assert(failed, 'the error is passed on');
        assert(!world.down.has(29), 'Control is up');
        // Only the key whose release itself failed can still be down.
        if (!(failsAt.code === 42 && !failsAt.isPressed))
            assert(!world.down.has(42), 'Shift is up');
    });
}
