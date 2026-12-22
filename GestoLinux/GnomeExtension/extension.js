// Gesto's GNOME Shell extension: the daemon's eyes and hands in a Wayland session. It talks to the daemon over a
// local socket in $XDG_RUNTIME_DIR and nothing else. Errors never reach the shell (a failed start only as a
// fixed text), and only their class is logged, because a message could carry what the user typed or selected.

import GLib from 'gi://GLib';
import Meta from 'gi://Meta';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Config from 'resource:///org/gnome/shell/misc/config.js';

import {DaemonLink} from './lib/connection.js';
import {Reporter} from './lib/reporter.js';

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
                onConnected: () => this._reporter?.reconnected(),
                onError: report,
            });
            this._reporter = new Reporter({send: message => this._link?.send(message), onError: report});
            this._reporter.enable();
            this._link.enable();
        } catch (error) {
            report(error);
            this.disable();
            // GNOME then marks the extension as failed, which the settings show. The original error stays here: its
            // message could carry what the user typed or selected.
            throw new Error('Gesto could not start');
        }
    }

    disable() {
        try {
            this._reporter?.disable();
        } catch (error) {
            report(error);
        }
        this._reporter = null;
        try {
            this._link?.disable();
        } catch (error) {
            report(error);
        }
        this._link = null;
    }
}
