// An actor that leaves is hidden at once and destroyed only after a frame, or after a short time.

import {RETIREMENT_MILLISECONDS, Retirement} from '../lib/logic/retirement.js';
import {assert, assertEqual, test} from './harness.js';

function setup({failsToDestroy = []} = {}) {
    const world = {log: [], watching: 0, timer: null};
    world.retirement = new Retirement({
        hide: actor => world.log.push(`hide ${actor}`),
        rename: actor => world.log.push(`rename ${actor}`),
        destroy: actor => {
            world.log.push(`destroy ${actor}`);
            if (failsToDestroy.includes(actor))
                throw new Error(`no ${actor}`);
        },
        watchFrame: () => {
            world.watching += 1;
        },
        stopWatching: () => {
            world.watching -= 1;
        },
        startTimer: milliseconds => {
            world.timer = milliseconds;
        },
        stopTimer: () => {
            world.timer = null;
        },
    });
    return world;
}

test('an actor that goes is hidden and renamed at once and destroyed only after a frame', () => {
    const world = setup();
    world.retirement.retire('bar');
    assertEqual(world.log, ['hide bar', 'rename bar'], 'at once');
    assertEqual(world.watching, 1, 'watching for a frame');
    assertEqual(world.timer, RETIREMENT_MILLISECONDS, 'and a time limit');
    world.retirement.flush();
    assertEqual(world.log, ['hide bar', 'rename bar', 'destroy bar'], 'after the frame');
    assertEqual(world.watching, 0, 'no frame watch stays');
    assertEqual(world.timer, null, 'no timer stays');
    assertEqual(world.retirement.count, 0, 'nothing waits');
});

test('several actors share one frame watch and one timer', () => {
    const world = setup();
    world.retirement.retire('a');
    world.retirement.retire('b');
    assertEqual(world.watching, 1, 'one watch');
    world.retirement.flush();
    assertEqual(world.log.filter(line => line.startsWith('destroy')), ['destroy a', 'destroy b'], 'both, in order');
});

test('the same actor twice is retired once', () => {
    const world = setup();
    world.retirement.retire('a');
    world.retirement.retire('a');
    world.retirement.flush();
    assertEqual(world.log.filter(line => line === 'destroy a').length, 1, 'destroyed once');
});

test('nothing and nothing again change nothing', () => {
    const world = setup();
    world.retirement.retire(null);
    world.retirement.retire(undefined);
    world.retirement.flush();
    world.retirement.flush();
    assertEqual(world.log, [], 'log');
    assertEqual(world.watching, 0, 'watch');
});

test('after a flush the next actor waits again', () => {
    const world = setup();
    world.retirement.retire('a');
    world.retirement.flush();
    world.retirement.retire('b');
    assertEqual(world.watching, 1, 'watching again');
    assertEqual(world.timer, RETIREMENT_MILLISECONDS, 'timer again');
});

test('an actor that cannot be destroyed does not keep the others, and the error goes on', () => {
    const world = setup({failsToDestroy: ['a']});
    world.retirement.retire('a');
    world.retirement.retire('b');
    let failed = false;
    try {
        world.retirement.flush();
    } catch (error) {
        failed = true;
    }
    assert(failed, 'the error is passed on');
    assert(world.log.includes('destroy b'), 'the other one is destroyed');
    assertEqual(world.watching, 0, 'no watch stays');
    assertEqual(world.retirement.count, 0, 'nothing waits');
});

test('clear destroys what waits and leaves no watch or timer', () => {
    const world = setup();
    world.retirement.retire('a');
    world.retirement.clear();
    assert(world.log.includes('destroy a'), 'destroyed');
    assertEqual(world.watching, 0, 'watch');
    assertEqual(world.timer, null, 'timer');
});
