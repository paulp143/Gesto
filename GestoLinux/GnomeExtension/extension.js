// Gesto's GNOME Shell extension: the daemon's eyes and hands in a Wayland session. It talks to the daemon over a
// local socket in $XDG_RUNTIME_DIR and nothing else. Errors never reach the shell, and only their class is
// logged, because a message could carry what the user typed or selected.

import GLib from 'gi://GLib';
import Meta from 'gi://Meta';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Config from 'resource:///org/gnome/shell/misc/config.js';

import {DaemonLink} from './lib/connection.js';

function report(error) {
    console.warn(`Gesto: ${error?.constructor?.name ?? 'error'}`);
}

export default class GestoExtension extends Extension {
    enable() {
        // On X11 the daemon does everything itself.
        if (!Meta.is_wayland_compositor())
            return;
        try {
            this._link = new DaemonLink({
                socketPath: GLib.build_filenamev([GLib.get_user_runtime_dir(), 'gesto-shell.sock']),
                extensionVersion: String(this.metadata['version-name'] ?? 'dev'),
                shellVersion: Config.PACKAGE_VERSION,
                onError: report,
            });
            this._link.enable();
        } catch (error) {
            report(error);
            this.disable();
        }
    }

    disable() {
        try {
            this._link?.disable();
        } catch (error) {
            report(error);
        }
        this._link = null;
    }
}
