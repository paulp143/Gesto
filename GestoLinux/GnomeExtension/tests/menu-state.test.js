// Which menu the shell shows and what goes back to the daemon: never anything while a menu is open.

import {MenuState} from '../lib/logic/menu-state.js';
import {assert, assertEqual, test} from './harness.js';

const ITEMS = [{icon: 'view-refresh-symbolic', title: 'Reload', shortcut: 'Ctrl+R'}, {icon: '', title: 'New Tab', shortcut: ''}];
const FUNCTION = {type: 'function-menu-open', menuId: 7, items: ITEMS};
const SEARCH = {type: 'search-menu-show', id: '3', titles: ['DuckDuckGo', 'Files']};

function setup({shows = true} = {}) {
    const world = {sent: [], menus: []};
    world.state = new MenuState({
        show: (rows, choose, closed) => {
            if (!shows)
                return null;
            const menu = {rows, choose, closed, isDestroyed: false};
            menu.destroy = () => {
                menu.isDestroyed = true;
            };
            world.menus.push(menu);
            return menu;
        },
        send: message => world.sent.push(message),
    });
    return world;
}

test('the chosen row of the function menu is sent only once the menu has closed', () => {
    const world = setup();
    world.state.handle(FUNCTION);
    assertEqual(world.menus[0].rows, ITEMS, 'rows');
    world.menus[0].choose(1);
    assertEqual(world.sent, [], 'while open');
    world.menus[0].closed();
    assertEqual(world.sent, [{type: 'function-menu-choose', menuId: 7, row: 1}], 'after closing');
    world.menus[0].closed();
    assertEqual(world.sent.length, 1, 'once');
});

test('a function menu closed without a choice sends nothing', () => {
    const world = setup();
    world.state.handle(FUNCTION);
    world.menus[0].closed();
    assertEqual(world.sent, [], 'sent');
});

test('a second menu replaces the first, whose rows and closing count no more', () => {
    const world = setup();
    world.state.handle(FUNCTION);
    world.state.handle({...FUNCTION, menuId: 8});
    assert(world.menus[0].isDestroyed, 'the first is gone');
    world.menus[0].choose(0);
    world.menus[0].closed();
    assertEqual(world.sent, [], 'the old menu');
    world.menus[1].choose(0);
    world.menus[1].closed();
    assertEqual(world.sent, [{type: 'function-menu-choose', menuId: 8, row: 0}], 'the new menu');
});

test('every reason of the daemon or the extension closes the menu without a word', () => {
    for (const reason of [
        state => state.handle({type: 'function-menu-close'}),
        state => state.handle({type: 'search-menu-hide'}),
        state => state.handle({type: 'stroke-begin'}),
        state => state.reset(),
    ]) {
        for (const message of [FUNCTION, SEARCH]) {
            const world = setup();
            world.state.handle(message);
            world.menus[0].choose(0);
            reason(world.state);
            assert(world.menus[0].isDestroyed, 'gone');
            world.menus[0].closed();
            assertEqual(world.sent, [], 'sent');
        }
    }
});

test('other messages leave the menu alone', () => {
    const world = setup();
    world.state.handle(FUNCTION);
    world.state.handle({type: 'hud-hide'});
    world.state.handle({type: 'help-bar-hide'});
    assert(!world.menus[0].isDestroyed, 'still open');
});

test('the search menu answers with the chosen row or that it was closed', () => {
    const chosen = setup();
    chosen.state.handle(SEARCH);
    assertEqual(chosen.menus[0].rows.map(row => row.title), ['DuckDuckGo', 'Files'], 'titles');
    chosen.menus[0].choose(1);
    chosen.menus[0].closed();
    assertEqual(chosen.sent, [{type: 'search-menu-choose', id: '3', row: 1}], 'chosen');

    const dismissed = setup();
    dismissed.state.handle(SEARCH);
    dismissed.menus[0].closed();
    assertEqual(dismissed.sent, [{type: 'search-menu-closed', id: '3'}], 'dismissed');
});

test('a menu the shell cannot show is reported closed to a search and dropped otherwise', () => {
    const world = setup({shows: false});
    world.state.handle(FUNCTION);
    world.state.handle(SEARCH);
    assertEqual(world.sent, [{type: 'search-menu-closed', id: '3'}], 'sent');
});

test('a menu that fails to show is reported closed to a search, so the daemon drops the text, and the error goes on', () => {
    for (const [message, expected] of [[SEARCH, [{type: 'search-menu-closed', id: '3'}]], [FUNCTION, []]]) {
        const world = {sent: []};
        world.state = new MenuState({
            show: () => {
                throw new Error('no menu');
            },
            send: sent => world.sent.push(sent),
        });
        let failed = false;
        try {
            world.state.handle(message);
        } catch (error) {
            failed = true;
        }
        assert(failed, 'the error is passed on');
        assertEqual(world.sent, expected, 'sent');
        // The cleanup of the caller follows with a reset, which has nothing left to say.
        world.state.reset();
        assertEqual(world.sent, expected, 'sent after the reset');
    }
});

test('a reset while the menu is still being built does not fail and leaves no menu behind', () => {
    const world = {sent: [], menus: []};
    world.state = new MenuState({
        show: () => {
            // A stroke begins while the shell builds the menu.
            world.state.reset();
            const menu = {isDestroyed: false, destroy() {
                this.isDestroyed = true;
            }};
            world.menus.push(menu);
            return menu;
        },
        send: sent => world.sent.push(sent),
    });
    world.state.handle(SEARCH);
    assert(world.menus[0].isDestroyed, 'destroyed');
    assertEqual(world.sent, [], 'sent');
});

test('a menu that closed by itself is destroyed with the next one or the reset', () => {
    const world = setup();
    world.state.handle(FUNCTION);
    world.menus[0].closed();
    assert(!world.menus[0].isDestroyed, 'not from its own callback');
    world.state.handle(FUNCTION);
    assert(world.menus[0].isDestroyed, 'with the next one');
    world.menus[1].closed();
    world.state.reset();
    assert(world.menus[1].isDestroyed, 'at the reset');
});
