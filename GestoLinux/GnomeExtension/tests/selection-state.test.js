// The read of the highlighted text: one at a time, at most 300 ms, cut to the size the daemon takes, and what is
// not wanted any more is never sent.

import {READ_TIMEOUT_MILLISECONDS, SelectionState} from '../lib/logic/selection-state.js';
import {MAXIMUM_SELECTION_BYTES} from '../lib/logic/wire.js';
import {assert, assertEqual, test} from './harness.js';

function setup() {
    const world = {sent: [], reads: [], timers: [], stopped: 0};
    world.state = new SelectionState({
        // The owner of the selection answers later, by calling the one it was given.
        read: answer => world.reads.push(answer),
        startTimer: (milliseconds, expired) => world.timers.push({milliseconds, expired}),
        stopTimer: () => {
            world.stopped += 1;
        },
        send: message => world.sent.push(message),
    });
    return world;
}

const READ = {type: 'selection-read', id: '4'};

test('the owner of the selection has 300 ms', () => {
    assertEqual(READ_TIMEOUT_MILLISECONDS, 300, 'limit');
    const world = setup();
    world.state.handle(READ);
    assertEqual(world.timers.map(timer => timer.milliseconds), [300], 'timer');
});

test('the text arrives and is sent once, with the timer stopped', () => {
    const world = setup();
    world.state.handle(READ);
    world.reads[0]('gestotest');
    world.reads[0]('again');
    assertEqual(world.sent, [{type: 'selection', id: '4', text: 'gestotest'}], 'sent');
    assert(world.stopped >= 1, 'the timer was stopped');
});

test('no text or an empty one is answered with none', () => {
    for (const text of [null, undefined, '']) {
        const world = setup();
        world.state.handle(READ);
        world.reads[0](text);
        assertEqual(world.sent, [{type: 'selection-none', id: '4'}], 'sent');
    }
});

test('an owner that does not answer in time gets none, and a late answer is dropped', () => {
    const world = setup();
    world.state.handle(READ);
    world.timers[0].expired();
    assertEqual(world.sent, [{type: 'selection-none', id: '4'}], 'after the limit');
    world.reads[0]('late');
    assertEqual(world.sent.length, 1, 'late answer');
});

test('the text is cut to what the daemon takes, never in the middle of a character', () => {
    const world = setup();
    world.state.handle(READ);
    world.reads[0]('ü'.repeat(MAXIMUM_SELECTION_BYTES));
    const [message] = world.sent;
    assertEqual(message.text.length, MAXIMUM_SELECTION_BYTES / 2, 'two bytes each');
});

test('a new read replaces the running one, whose answer counts no more', () => {
    const world = setup();
    world.state.handle(READ);
    world.state.handle({type: 'selection-read', id: '5'});
    world.reads[0]('first');
    world.timers[0].expired();
    assertEqual(world.sent, [], 'the first read is over');
    world.reads[1]('second');
    assertEqual(world.sent, [{type: 'selection', id: '5', text: 'second'}], 'the second');
});

test('a hidden menu, a new stroke and clear() end the read without a word', () => {
    for (const end of [
        state => state.handle({type: 'search-menu-hide'}),
        state => state.handle({type: 'stroke-begin'}),
        state => state.clear(),
    ]) {
        const world = setup();
        world.state.handle(READ);
        end(world.state);
        world.reads[0]('text');
        world.timers[0].expired();
        assertEqual(world.sent, [], 'sent');
        assert(world.stopped >= 1, 'the timer was stopped');
    }
});

test('other messages leave a running read alone', () => {
    const world = setup();
    world.state.handle(READ);
    world.state.handle({type: 'hud-hide'});
    world.reads[0]('text');
    assertEqual(world.sent, [{type: 'selection', id: '4', text: 'text'}], 'sent');
});
