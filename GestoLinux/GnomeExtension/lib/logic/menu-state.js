// Which menu the shell shows, the function menu or the search menu, and what goes back to the daemon for it. One at
// a time. A choice is sent only once the menu has closed: only then has the window below the focus again. No GNOME
// imports; lib/menus.js builds what this asks for.

export class MenuState {
    /**
     * `effects`: `show(rows, choose(row), closed())`, which returns a menu with `destroy()` or `null` if none can be
     * shown, and `send(message)`. Rows are `{icon, title, shortcut}`.
     */
    constructor(effects) {
        this._effects = effects;
        /** The open menu: `{menu, answer(row), row}`. */
        this._open = null;
        /** A menu that closed by itself, to be destroyed outside its own callback. */
        this._closedMenu = null;
    }

    /** The daemon's messages about menus, and the start of a stroke, which closes them. */
    handle(message) {
        if (message.type === 'function-menu-open') {
            this._show(message.items, row => row === null
                ? null : {type: 'function-menu-choose', menuId: message.menuId, row});
        } else if (message.type === 'search-menu-show') {
            const rows = message.titles.map(title => ({icon: '', title, shortcut: ''}));
            this._show(rows, row => row === null
                ? {type: 'search-menu-closed', id: message.id}
                : {type: 'search-menu-choose', id: message.id, row});
        } else if (message.type === 'function-menu-close' || message.type === 'search-menu-hide' ||
            message.type === 'stroke-begin') {
            this.reset();
        }
    }

    /** No menu stays, and nothing is reported: the daemon asked for it, is gone, or the extension ends. */
    reset() {
        const open = this._open;
        this._open = null;
        this._destroyClosed();
        // Without a menu yet while the shell is still building it.
        open?.menu?.destroy();
    }

    _show(rows, answer) {
        this.reset();
        const open = {menu: null, answer, row: null};
        this._open = open;
        let menu;
        try {
            menu = this._effects.show(rows, row => this._chosen(open, row), () => this._closed(open));
        } catch (error) {
            // A search that cannot be shown is over: the daemon drops the selected text now, not after its limit.
            if (this._open === open) {
                this._open = null;
                this._report(open);
            }
            throw error;
        }
        if (this._open !== open) {
            // Reset while the menu was built: nobody wants it any more.
            menu?.destroy();
            return;
        }
        open.menu = menu;
        if (open.menu !== null)
            return;
        this._open = null;
        this._report(open);
    }

    _chosen(open, row) {
        if (open === this._open)
            open.row = row;
    }

    _closed(open) {
        if (open !== this._open)
            return;
        this._open = null;
        this._closedMenu = open.menu;
        this._report(open);
    }

    _report(open) {
        const message = open.answer(open.row);
        if (message !== null)
            this._effects.send(message);
    }

    _destroyClosed() {
        const menu = this._closedMenu;
        this._closedMenu = null;
        menu?.destroy();
    }
}
