// The function menu and the search menu as menus of the shell, at the pointer. The shell takes the keyboard and the
// pointer for them itself: Esc or a click outside closes them, and the window below keeps its place as the focused
// one. Titles and symbols come ready from the daemon. What is shown and sent is decided in lib/logic/menu-state.js.

import Clutter from 'gi://Clutter';
import St from 'gi://St';

import * as BoxPointer from 'resource:///org/gnome/shell/ui/boxpointer.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';

import {MenuState} from './logic/menu-state.js';

const SHORTCUT_STYLE = 'margin-left: 24px; opacity: 0.55;';

export class Menus {
    /** `send(message)` sends to the daemon over the main connection. */
    constructor({send, onError}) {
        this._onError = onError;
        this._state = new MenuState({
            show: (rows, choose, closed) => this._show(rows, choose, closed),
            send,
        });
    }

    handle(message) {
        this._guard(() => this._state.handle(message));
    }

    /** The daemon is gone, or the extension is disabled: no menu and no grab of one stays. */
    clear() {
        this._guard(() => this._state.reset());
    }

    _show(rows, choose, closed) {
        const [x, y] = global.get_pointer();
        Main.layoutManager.setDummyCursorGeometry(x, y, 0, 0);
        // The box pointer keeps the menu on the monitor, also at its edges.
        const menu = new PopupMenu.PopupMenu(Main.layoutManager.dummyCursor, 0, St.Side.TOP);
        Main.uiGroup.add_child(menu.actor);
        menu.actor.hide();
        menu.actor.name = 'gesto-menu';
        const manager = new PopupMenu.PopupMenuManager(Main.layoutManager.dummyCursor);
        const destroy = () => {
            // Closing first gives the grab back.
            menu.close(BoxPointer.PopupAnimation.NONE);
            manager.removeMenu(menu);
            menu.destroy();
        };
        try {
            manager.addMenu(menu);
            rows.forEach((row, index) => {
                const item = row.icon === ''
                    ? new PopupMenu.PopupMenuItem(row.title)
                    : new PopupMenu.PopupImageMenuItem(row.title, row.icon);
                if (row.shortcut !== '') {
                    item.add_child(new St.Label({
                        text: row.shortcut, style: SHORTCUT_STYLE, x_expand: true, x_align: Clutter.ActorAlign.END,
                    }));
                }
                item.connect('activate', () => this._guard(() => choose(index)));
                menu.addMenuItem(item);
            });
            // Emitted when the menu has closed. Without animations that is a moment before the shell gives its grab
            // back, so the daemon does not type at once but asks the modifiers first, over the main connection.
            menu.connect('menu-closed', () => this._guard(closed));
            menu.open(BoxPointer.PopupAnimation.FULL);
        } catch (error) {
            destroy();
            throw error;
        }
        if (menu.isOpen)
            return {destroy};
        destroy();
        return null;
    }

    /** No error may reach the shell, and none may leave a menu behind. */
    _guard(body) {
        try {
            body();
        } catch (error) {
            this._onError(error);
            try {
                this._state.reset();
            } catch (secondError) {
                this._onError(secondError);
            }
        }
    }
}
