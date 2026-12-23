// The trigger in the extension, and above all its grab: whatever happens, it is given back.

import {MAXIMUM_GRAB_MILLISECONDS, REPLAY_MILLISECONDS, TriggerState, WAIT_ACTION_MODE} from '../lib/logic/trigger-state.js';
import {assert, assertEqual, test} from './harness.js';

const CONTROL = 2;
const ALT = 4;
const CONTROL_ALT = 6;
const HELD = 8;
const CONTROL_HELD = 4;
const SHIFT_HELD = 1;
const BUTTON = 256;
const ALT_L = 0xffe9;
const LETTER_C = 0x63;
const F9 = 67;
const F9_KEYCODE = 75;

function setup({grabs = true, failingTimer = false, taken = false} = {}) {
    const world = {sent: [], grabbed: 0, timer: null, bound: null, tracking: false, played: [], rebind: null, state: 0,
        modes: []};
    world.taken = taken;
    world.trigger = new TriggerState({
        // `isStroke` says who takes the grab: a stroke, or the wait for a release.
        grab: isStroke => {
            world.modes.push(isStroke);
            if (grabs)
                world.grabbed += 1;
            return grabs;
        },
        release: () => {
            world.grabbed -= 1;
        },
        startTimer: milliseconds => {
            if (failingTimer)
                throw new Error('no timer');
            world.timer = milliseconds;
        },
        stopTimer: () => {
            world.timer = null;
        },
        bind: (code, mask) => {
            if (world.taken)
                return false;
            world.bound = {code, mask};
            return true;
        },
        unbind: () => {
            world.bound = null;
        },
        track: () => {
            world.tracking = true;
        },
        untrack: () => {
            world.tracking = false;
        },
        playKey: (code, missing) => {
            world.played.push(code);
            world.missing = missing;
        },
        startRebindTimer: milliseconds => {
            world.rebind = milliseconds;
        },
        stopRebindTimer: () => {
            world.rebind = null;
        },
        modifierState: () => world.state,
        isModal: () => world.modal === true,
        send: message => world.sent.push(message),
    });
    return world;
}

const released = id => [{type: 'modifiers-released', id}];
const DOWN = {type: 'trigger-down'};
const UP = {type: 'trigger-up'};

/** Modifiers alone as the trigger, held, after a movement far enough to start the stroke. */
function movingWith(world, state) {
    world.state = state;
    world.trigger.pointerMoved(100, 100, state);
    world.trigger.pointerMoved(120, 100, state);
}

test('a wait with nothing held is answered at once without a grab', () => {
    const world = setup();
    world.trigger.wait('1', ALT, 0);
    assertEqual(world.sent, released('1'), 'answer');
    assertEqual(world.grabbed, 0, 'grabs');
});

test('a wait with a held modifier grabs with a limit until the release', () => {
    const world = setup();
    world.trigger.wait('1', ALT, HELD);
    assertEqual(world.sent, [], 'no answer yet');
    assertEqual(world.grabbed, 1, 'grabbed');
    assertEqual(world.timer, MAXIMUM_GRAB_MILLISECONDS, 'limit');
    world.trigger.keyReleased(HELD, LETTER_C, 54);
    world.trigger.movedInGrab(HELD);
    assertEqual(world.grabbed, 1, 'still held');
    world.trigger.keyReleased(HELD, ALT_L, 64);
    world.trigger.keyReleased(0, ALT_L, 64);
    assertEqual(world.sent, released('1'), 'one answer');
    assertEqual(world.grabbed, 0, 'given back');
    assertEqual(world.timer, null, 'timer stopped');
});

test('a missed release shows in the next event', () => {
    const world = setup();
    world.trigger.wait('1', ALT, HELD);
    world.trigger.movedInGrab(0);
    assertEqual(world.sent, released('1'), 'answer');
    assertEqual(world.grabbed, 0, 'given back');
});

for (const [name, end] of [
    ['the limit', world => world.trigger.expired()],
    ['the end of the connection or disable()', world => world.trigger.reset()],
    ['its cancel', world => world.trigger.cancelWait('1')],
]) {
    test(`${name} gives the grab of a wait back and reports nothing`, () => {
        const world = setup();
        world.trigger.wait('1', ALT, HELD);
        end(world);
        end(world);
        assertEqual(world.grabbed, 0, 'given back');
        assertEqual(world.timer, null, 'timer stopped');
        world.trigger.keyReleased(0, ALT_L, 64);
        assertEqual(world.sent, [], 'nothing reported');
    });
}

test('the cancel of another wait changes nothing', () => {
    const world = setup();
    world.trigger.wait('2', ALT, HELD);
    world.trigger.cancelWait('1');
    assertEqual(world.grabbed, 1, 'still held');
});

test('a second wait never stacks a second grab', () => {
    const world = setup();
    world.trigger.wait('1', ALT, HELD);
    world.trigger.wait('2', ALT, HELD);
    assertEqual(world.grabbed, 1, 'one grab');
    world.trigger.movedInGrab(0);
    assertEqual(world.sent, released('2'), 'the newer one is answered');
    assertEqual(world.grabbed, 0, 'given back');
});

test('without a grab nothing waits', () => {
    const world = setup({grabs: false});
    world.trigger.wait('1', ALT, HELD);
    assert(!world.trigger.holdsGrab, 'holds nothing');
    world.trigger.movedInGrab(0);
    assertEqual(world.sent, [], 'nothing reported');
});

test('a grab never stays without its limit', () => {
    const world = setup({failingTimer: true});
    let failed = false;
    try {
        world.trigger.wait('1', ALT, HELD);
    } catch {
        failed = true;
    }
    assert(failed, 'the error is passed on');
    assertEqual(world.grabbed, 0, 'given back');
});

test('a key alone: down at the press, up at the release of that key only', () => {
    const world = setup();
    world.trigger.watch('key', F9, 0);
    assertEqual(world.bound, {code: F9, mask: 0}, 'bound');
    world.trigger.activated();
    world.trigger.activated();
    assertEqual(world.sent, [DOWN], 'one press');
    assertEqual(world.grabbed, 1, 'grabbed');
    world.trigger.keyReleased(0, LETTER_C, 54);
    world.trigger.movedInGrab(0);
    assertEqual(world.sent, [DOWN], 'still held');
    world.trigger.keyReleased(0, 0xffc6, F9_KEYCODE);
    assertEqual(world.sent, [DOWN, UP], 'released');
    assertEqual(world.grabbed, 0, 'given back');
});

test('a key pressed while a mouse button is held takes no grab and is played back', () => {
    const world = setup();
    world.trigger.watch('key', F9, 0);
    world.state = BUTTON;
    world.trigger.activated();
    assertEqual(world.sent, [], 'no stroke');
    assertEqual(world.grabbed, 0, 'no grab');
    assertEqual(world.played, [F9], 'played to the app');
    assertEqual(world.rebind, REPLAY_MILLISECONDS, 'bound again later');
});

test('a key pressed with a held button also ends a wait', () => {
    const world = setup();
    world.trigger.watch('key', F9, CONTROL);
    world.trigger.wait('1', CONTROL, CONTROL_HELD);
    assertEqual(world.grabbed, 1, 'waiting');
    world.state = CONTROL_HELD | BUTTON;
    // The press arrives at the grab itself: the shell filters the binding while the wait holds the keyboard.
    world.trigger.keyPressed(CONTROL_HELD | BUTTON, F9_KEYCODE);
    assertEqual(world.grabbed, 0, 'no grab');
    assertEqual(world.played, [F9], 'played to the app');
    assertEqual(world.sent, [], 'no stroke');
});

test('the trigger key pressed again during a wait ends it and starts the next stroke', () => {
    const world = setup();
    world.trigger.watch('key', F9, CONTROL);
    world.trigger.wait('1', CONTROL, CONTROL_HELD);
    world.state = CONTROL_HELD;
    world.trigger.keyPressed(CONTROL_HELD, F9_KEYCODE);
    // Both the binding and the press may report it; the stroke starts once.
    world.trigger.activated();
    assertEqual(world.sent, [DOWN], 'one press');
    assertEqual(world.grabbed, 1, 'the grab of the stroke');
    assertEqual(world.modes, [false, true], 'the wait and then the stroke took it');
    world.trigger.keyReleased(CONTROL_HELD, 0xffc6, F9_KEYCODE);
    assertEqual(world.sent, [DOWN, UP], 'released');
    assertEqual(world.grabbed, 0, 'given back');
});

test('another key, other modifiers, or no wait: a key press at the grab starts nothing', () => {
    const world = setup();
    world.trigger.watch('key', F9, CONTROL);
    // No grab at all.
    world.trigger.keyPressed(CONTROL_HELD, F9_KEYCODE);
    world.trigger.wait('1', CONTROL, CONTROL_HELD);
    world.trigger.keyPressed(CONTROL_HELD, 54);
    world.trigger.keyPressed(CONTROL_HELD | SHIFT_HELD, F9_KEYCODE);
    world.trigger.keyPressed(0, F9_KEYCODE);
    assertEqual(world.sent, [], 'nothing sent');
    assertEqual(world.grabbed, 1, 'the wait goes on');
    // A stroke ignores presses, the key repeats while it is held.
    world.trigger.keyReleased(0, 0xffe3, 37);
    world.trigger.activated();
    world.trigger.keyPressed(CONTROL_HELD, F9_KEYCODE);
    assertEqual(world.sent, [{type: 'modifiers-released', id: '1'}, DOWN], 'only the one stroke');
});

test('only a key trigger takes a key press at the grab', () => {
    const world = setup();
    world.trigger.watch('modifiers', 0, CONTROL);
    world.trigger.wait('1', CONTROL, CONTROL_HELD);
    world.trigger.keyPressed(CONTROL_HELD, F9_KEYCODE);
    assertEqual(world.sent, [], 'nothing sent');
    assertEqual(world.grabbed, 1, 'the wait goes on');
});

test('a wait takes the keyboard in the action mode that lets the own binding through, a stroke does not', () => {
    const world = setup();
    world.trigger.wait('1', ALT, HELD);
    world.trigger.cancelWait('1');
    world.trigger.watch('key', F9, 0);
    world.trigger.activated();
    assertEqual(world.modes, [false, true], 'wait, then stroke');
    // One bit of its own, away from the bits of Shell.ActionMode (NONE to POPUP, bit 0 to 7 in GNOME 46), so a
    // binding for ALL passes and the window switcher, which is bound for NORMAL, does not.
    assert(WAIT_ACTION_MODE > 0 && (WAIT_ACTION_MODE & (WAIT_ACTION_MODE - 1)) === 0, 'one bit');
    assert((WAIT_ACTION_MODE & 0xffff) === 0, 'none of the low bits that the shell uses');
});

test('a taken key is reported and nothing stays bound', () => {
    const world = setup({taken: true});
    world.trigger.watch('key', F9, 0);
    assertEqual(world.sent, [{type: 'trigger-unavailable'}], 'reported');
    world.trigger.activated();
    assertEqual(world.grabbed, 0, 'no grab');
});

test('a tapped key is played back and bound again only later', () => {
    const world = setup();
    world.trigger.watch('key', F9, 0);
    world.trigger.replay();
    assertEqual(world.played, [F9], 'played');
    assertEqual(world.bound, null, 'unbound while it plays');
    assertEqual(world.rebind, REPLAY_MILLISECONDS, 'timer');
    world.trigger.rebind();
    assertEqual(world.bound, {code: F9, mask: 0}, 'bound again');
});

test('a tap whose Control came up before the key is played with a virtual Control', () => {
    const world = setup();
    world.trigger.watch('key', F9, CONTROL);
    world.state = 0;
    world.trigger.replay();
    assertEqual(world.played, [F9], 'played');
    assertEqual(world.missing, CONTROL, 'Control is missing');
});

test('a tap whose key came up before Control presses nothing extra', () => {
    const world = setup();
    world.trigger.watch('key', F9, CONTROL);
    world.state = CONTROL_HELD;
    world.trigger.replay();
    assertEqual(world.missing, 0, 'Control is still held');
});

test('of two modifiers only the released one is missing', () => {
    const world = setup();
    world.trigger.watch('key', F9, CONTROL_ALT);
    world.state = CONTROL_HELD;
    world.trigger.replay();
    assertEqual(world.missing, ALT, 'only Alt');
});

/** A tapped Ctrl+F9 with Control still held, played back but not yet through. */
function replaying() {
    const world = setup();
    world.trigger.watch('key', F9, CONTROL);
    world.state = CONTROL_HELD;
    world.trigger.replay();
    return world;
}

test('a wait during a replay takes the keyboard only after it, so the played key reaches the app', () => {
    const world = replaying();
    world.trigger.wait('1', CONTROL, CONTROL_HELD);
    assertEqual(world.grabbed, 0, 'no grab while the key is played');
    // The press of the played key arrives now: without a grab it starts nothing.
    world.trigger.keyPressed(CONTROL_HELD, F9_KEYCODE);
    assertEqual(world.sent, [], 'no stroke');
    world.trigger.rebind();
    assertEqual(world.bound, {code: F9, mask: CONTROL}, 'bound again');
    assertEqual(world.grabbed, 1, 'now waiting');
    world.state = 0;
    world.trigger.movedInGrab(0);
    assertEqual(world.sent, released('1'), 'one answer');
});

test('modifiers that came up during a replay answer the deferred wait at its end', () => {
    const world = replaying();
    world.trigger.wait('1', CONTROL, CONTROL_HELD);
    world.state = 0;
    world.trigger.rebind();
    assertEqual(world.sent, released('1'), 'answered');
    assertEqual(world.grabbed, 0, 'no grab');
});

for (const [name, end] of [
    ['its cancel', world => world.trigger.cancelWait('1')],
    ['the end of the connection, disable() or the lock screen', world => world.trigger.reset()],
]) {
    test(`${name} drops the deferred wait`, () => {
        const world = replaying();
        world.trigger.wait('1', CONTROL, CONTROL_HELD);
        end(world);
        world.trigger.rebind();
        assertEqual(world.grabbed, 0, 'no grab');
        assertEqual(world.sent, [], 'nothing reported');
    });
}

test('a newer wait replaces the deferred one, and the cancel of the old one changes nothing', () => {
    const world = replaying();
    world.trigger.wait('1', CONTROL, CONTROL_HELD);
    world.trigger.wait('2', CONTROL, CONTROL_HELD);
    world.trigger.cancelWait('1');
    world.trigger.rebind();
    assertEqual(world.grabbed, 1, 'waiting');
    world.trigger.movedInGrab(0);
    assertEqual(world.sent, released('2'), 'the newer one');
});

test('a watch that ends during a replay keeps the deferred wait and binds nothing', () => {
    const world = replaying();
    world.trigger.wait('1', CONTROL, CONTROL_HELD);
    world.trigger.watch('none', 0, 0);
    assertEqual(world.rebind, REPLAY_MILLISECONDS, 'the wait still waits for the replay');
    assertEqual(world.grabbed, 0, 'no grab yet');
    world.trigger.rebind();
    assertEqual(world.bound, null, 'not bound');
    assertEqual(world.grabbed, 1, 'waiting');
});

test('the end of the connection after the watch ended during a replay leaves no timer', () => {
    const world = replaying();
    world.trigger.wait('1', CONTROL, CONTROL_HELD);
    world.trigger.watch('none', 0, 0);
    world.trigger.reset();
    assertEqual(world.rebind, null, 'timer stopped');
});

test('a failure of the watch is reported so the daemon falls back to the right button', () => {
    const world = setup();
    world.trigger.watch('key', F9, 0);
    world.trigger.failed();
    assertEqual(world.sent, [{type: 'trigger-unavailable'}], 'reported');
    assertEqual(world.bound, null, 'unbound');
});

test('a failure without any watch is reported too, as a failed answer may leave a wait of the daemon open', () => {
    const world = setup();
    world.trigger.failed();
    assertEqual(world.sent, [{type: 'trigger-unavailable'}], 'reported');
});

test('modifiers alone: no stroke starts over a modal of the shell, and not before the keys were up once', () => {
    const world = setup();
    world.trigger.watch('modifiers', 0, ALT);
    world.modal = true;
    movingWith(world, HELD);
    assertEqual(world.sent, [], 'nothing over the window switcher');
    world.modal = false;
    movingWith(world, HELD);
    assertEqual(world.sent, [], 'the keys are still the ones of the switcher');
    world.trigger.pointerMoved(100, 100, 0);
    movingWith(world, HELD);
    assertEqual(world.sent, [DOWN], 'after a release a stroke starts again');
});

test('modifiers alone: a modal that opens between the start and the distance discards the start', () => {
    const world = setup();
    world.trigger.watch('modifiers', 0, ALT);
    world.trigger.pointerMoved(100, 100, HELD);
    world.modal = true;
    world.trigger.pointerMoved(140, 100, HELD);
    assertEqual(world.grabbed, 0, 'no grab');
});

test('nothing is bound again after the watch ended during a replay', () => {
    const world = setup();
    world.trigger.watch('key', F9, 0);
    world.trigger.replay();
    world.trigger.watch('none', 0, 0);
    assertEqual(world.rebind, null, 'timer stopped');
    world.trigger.rebind();
    assertEqual(world.bound, null, 'not bound');
});

for (const [name, end] of [
    ['a pause or another trigger', world => world.trigger.watch('none', 0, 0)],
    ['the end of the connection, disable() or the lock screen', world => world.trigger.reset()],
    ['the limit', world => world.trigger.expired()],
]) {
    test(`${name} gives the grab of a held key back and reports nothing`, () => {
        const world = setup();
        world.trigger.watch('key', F9, 0);
        world.trigger.activated();
        end(world);
        assertEqual(world.grabbed, 0, 'given back');
        assertEqual(world.timer, null, 'timer stopped');
        world.trigger.keyReleased(0, 0xffc6, F9_KEYCODE);
        assertEqual(world.sent, [DOWN], 'no release reported');
    });
}

test('the end of the watch unbinds the key and stops watching the pointer', () => {
    const world = setup();
    world.trigger.watch('key', F9, 0);
    world.trigger.watch('modifiers', 0, ALT);
    assertEqual(world.bound, null, 'unbound');
    assert(world.tracking, 'watches the pointer');
    world.trigger.reset();
    assert(!world.tracking, 'no longer');
});

test('modifiers alone: a tap without movement does nothing', () => {
    const world = setup();
    world.trigger.watch('modifiers', 0, ALT);
    world.trigger.pointerMoved(100, 100, HELD);
    world.trigger.pointerMoved(108, 100, HELD);
    assertEqual(world.sent, [], 'not far enough');
    assertEqual(world.grabbed, 0, 'no grab');
});

for (const [name, state] of [
    ['no matching key', 0],
    ['another modifier', SHIFT_HELD],
    ['too many modifiers', HELD | SHIFT_HELD],
    ['a pressed mouse button', HELD | BUTTON],
]) {
    test(`modifiers alone: movement with ${name} starts nothing`, () => {
        const world = setup();
        world.trigger.watch('modifiers', 0, ALT);
        movingWith(world, state);
        assertEqual(world.sent, [], 'nothing');
        assertEqual(world.grabbed, 0, 'no grab');
    });
}

test('modifiers alone: the distance counts from where the keys first matched', () => {
    const world = setup();
    world.trigger.watch('modifiers', 0, ALT);
    world.trigger.pointerMoved(100, 100, HELD);
    world.trigger.pointerMoved(150, 100, 0);
    world.trigger.pointerMoved(200, 100, HELD);
    assertEqual(world.sent, [], 'a new start');
    world.state = HELD;
    world.trigger.pointerMoved(200, 109, HELD);
    assertEqual(world.sent, [DOWN], 'started');
});

test('modifiers alone: up as soon as one of the keys comes up', () => {
    const world = setup();
    world.trigger.watch('modifiers', 0, CONTROL_ALT);
    movingWith(world, CONTROL_HELD | HELD);
    world.trigger.movedInGrab(CONTROL_HELD | HELD | SHIFT_HELD);
    world.trigger.keyReleased(CONTROL_HELD | HELD, LETTER_C, 54);
    assertEqual(world.sent, [DOWN], 'still held');
    world.trigger.keyReleased(CONTROL_HELD | HELD, ALT_L, 64);
    assertEqual(world.sent, [DOWN, UP], 'released');
    assertEqual(world.grabbed, 0, 'given back');
});

test('modifiers alone: a release before the grab ends the stroke at once', () => {
    const world = setup();
    world.trigger.watch('modifiers', 0, ALT);
    world.trigger.pointerMoved(100, 100, HELD);
    world.state = 0;
    world.trigger.pointerMoved(120, 100, HELD);
    assertEqual(world.sent, [DOWN, UP], 'down and up');
    assertEqual(world.grabbed, 0, 'given back');
});

test('modifiers alone: after the limit the keys must come up before the next stroke', () => {
    const world = setup();
    world.trigger.watch('modifiers', 0, ALT);
    movingWith(world, HELD);
    world.trigger.expired();
    movingWith(world, HELD);
    assertEqual(world.sent, [DOWN], 'blocked');
    world.trigger.pointerMoved(100, 100, 0);
    movingWith(world, HELD);
    assertEqual(world.sent, [DOWN, DOWN], 'free again');
});
