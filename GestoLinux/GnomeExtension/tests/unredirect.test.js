// Unredirecting is off exactly while something of Gesto is visible, switched once each way.

import {UnredirectGuard} from '../lib/logic/unredirect.js';
import {assert, assertEqual, test} from './harness.js';

function setup({failsToDisable = false, failsToEnable = false} = {}) {
    const world = {calls: []};
    world.guard = new UnredirectGuard({
        disable: () => {
            world.calls.push('disable');
            if (failsToDisable)
                throw new Error('disable');
        },
        enable: () => {
            world.calls.push('enable');
            if (failsToEnable)
                throw new Error('enable');
        },
    });
    return world;
}

test('nothing is switched while nothing is visible', () => {
    const world = setup();
    world.guard.set('hud', false);
    world.guard.reset();
    assertEqual(world.calls, [], 'calls');
});

test('the first thing that becomes visible switches once, the last one that goes switches back once', () => {
    const world = setup();
    world.guard.set('trail', true);
    world.guard.set('hud', true);
    world.guard.set('hud', true);
    assertEqual(world.calls, ['disable'], 'while visible');
    world.guard.set('trail', false);
    assertEqual(world.calls, ['disable'], 'the HUD is still there');
    world.guard.set('hud', false);
    world.guard.set('hud', false);
    assertEqual(world.calls, ['disable', 'enable'], 'after');
});

test('the help bar counts like the line and the HUD', () => {
    const world = setup();
    world.guard.set('help', true);
    world.guard.set('trail', true);
    world.guard.set('help', false);
    assertEqual(world.calls, ['disable'], 'the line is still there');
    world.guard.set('trail', false);
    assertEqual(world.calls, ['disable', 'enable'], 'after');
});

test('a reset switches back once, also when more than one thing was visible', () => {
    const world = setup();
    world.guard.set('trail', true);
    world.guard.set('hud', true);
    world.guard.set('help', true);
    world.guard.reset();
    world.guard.reset();
    assertEqual(world.calls, ['disable', 'enable'], 'calls');
});

test('it starts over after a reset', () => {
    const world = setup();
    world.guard.set('hud', true);
    world.guard.reset();
    world.guard.set('hud', true);
    world.guard.set('hud', false);
    assertEqual(world.calls, ['disable', 'enable', 'disable', 'enable'], 'calls');
});

test('a failed disable leaves nothing to undo', () => {
    const world = setup({failsToDisable: true});
    let failed = false;
    try {
        world.guard.set('hud', true);
    } catch (error) {
        failed = true;
    }
    assert(failed, 'the error is passed on');
    // The cleanup of the caller must not ask for an enable that has no disable.
    world.guard.reset();
    assertEqual(world.calls, ['disable'], 'no enable without a disable');
});

test('a failed enable is not asked a second time', () => {
    const world = setup({failsToEnable: true});
    world.guard.set('hud', true);
    try {
        world.guard.set('hud', false);
    } catch (error) {
        // The cleanup of the caller follows with a reset.
    }
    world.guard.reset();
    assertEqual(world.calls, ['disable', 'enable'], 'calls');
});
