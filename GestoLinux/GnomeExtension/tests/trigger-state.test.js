// The grab of the extension: whatever happens, it is given back.

import {MAXIMUM_GRAB_MILLISECONDS, TriggerState} from '../lib/logic/trigger-state.js';
import {assert, assertEqual, test} from './harness.js';

const ALT = 4;
const HELD = 8;
const ALT_L = 0xffe9;

function setup({grabs = true, failingTimer = false} = {}) {
    const world = {sent: [], grabbed: 0, timer: null};
    world.state = new TriggerState({
        grab: () => {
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
        send: message => world.sent.push(message),
    });
    return world;
}

const released = id => [{type: 'modifiers-released', id}];

test('a wait with nothing held is answered at once without a grab', () => {
    const world = setup();
    world.state.wait('1', ALT, 0);
    assertEqual(world.sent, released('1'), 'answer');
    assertEqual(world.grabbed, 0, 'grabs');
});

test('a wait with a held modifier grabs with a limit until the release', () => {
    const world = setup();
    world.state.wait('1', ALT, HELD);
    assertEqual(world.sent, [], 'no answer yet');
    assertEqual(world.grabbed, 1, 'grabbed');
    assertEqual(world.timer, MAXIMUM_GRAB_MILLISECONDS, 'limit');
    world.state.keyReleased(HELD, 0x63);
    world.state.moved(HELD);
    assertEqual(world.grabbed, 1, 'still held');
    world.state.keyReleased(HELD, ALT_L);
    world.state.keyReleased(0, ALT_L);
    assertEqual(world.sent, released('1'), 'one answer');
    assertEqual(world.grabbed, 0, 'given back');
    assertEqual(world.timer, null, 'timer stopped');
});

test('a missed release shows in the next event', () => {
    const world = setup();
    world.state.wait('1', ALT, HELD);
    world.state.moved(0);
    assertEqual(world.sent, released('1'), 'answer');
    assertEqual(world.grabbed, 0, 'given back');
});

for (const [name, end] of [
    ['the limit', world => world.state.expired()],
    ['the end of the connection, a pause or disable()', world => world.state.reset()],
    ['its cancel', world => world.state.cancelWait('1')],
]) {
    test(`${name} gives the grab back and reports nothing`, () => {
        const world = setup();
        world.state.wait('1', ALT, HELD);
        end(world);
        end(world);
        assertEqual(world.grabbed, 0, 'given back');
        assertEqual(world.timer, null, 'timer stopped');
        world.state.keyReleased(0, ALT_L);
        assertEqual(world.sent, [], 'nothing reported');
    });
}

test('the cancel of another wait changes nothing', () => {
    const world = setup();
    world.state.wait('2', ALT, HELD);
    world.state.cancelWait('1');
    assertEqual(world.grabbed, 1, 'still held');
    world.state.reset();
});

test('a second wait never stacks a second grab', () => {
    const world = setup();
    world.state.wait('1', ALT, HELD);
    world.state.wait('2', ALT, HELD);
    assertEqual(world.grabbed, 1, 'one grab');
    world.state.moved(0);
    assertEqual(world.sent, released('2'), 'the newer one is answered');
    assertEqual(world.grabbed, 0, 'given back');
});

test('without a grab nothing waits', () => {
    const world = setup({grabs: false});
    world.state.wait('1', ALT, HELD);
    assert(!world.state.holdsGrab, 'holds nothing');
    world.state.moved(0);
    assertEqual(world.sent, [], 'nothing reported');
});

test('a grab never stays without its limit', () => {
    const world = setup({failingTimer: true});
    let failed = false;
    try {
        world.state.wait('1', ALT, HELD);
    } catch {
        failed = true;
    }
    assert(failed, 'the error is passed on');
    assertEqual(world.grabbed, 0, 'given back');
});
