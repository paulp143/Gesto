// Gesto's GNOME Shell extension: the daemon's eyes and hands in a Wayland session. It talks to the daemon over a
// local socket in $XDG_RUNTIME_DIR and nothing else. Errors never reach the shell (a failed start only as a
// fixed text), and only their class is logged, because a message could carry what the user typed or selected.

import GLib from 'gi://GLib';
import Meta from 'gi://Meta';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Config from 'resource:///org/gnome/shell/misc/config.js';

import {DaemonLink} from './lib/connection.js';
import {Launcher} from './lib/launcher.js';
import {Menus} from './lib/menus.js';
import {Overlay} from './lib/overlay.js';
import {Reporter} from './lib/reporter.js';
import {SelectionReader} from './lib/selection.js';
import {TriggerControl} from './lib/trigger.js';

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
                onMessage: (message, reply) => {
                    this._trigger?.handle(message, reply);
                    this._overlay?.handle(message);
                    this._menus?.handle(message);
                    this._selection?.handle(message);
                    this._launcher?.handle(message);
                },
                onDisconnected: () => {
                    this._trigger?.disconnected();
                    this._selection?.clear();
                    this._menus?.clear();
                    this._overlay?.clear();
                },
                onError: report,
            });
            this._overlay = new Overlay({onError: report});
            this._menus = new Menus({send: message => this._link?.send(message), onError: report});
            this._selection = new SelectionReader({send: message => this._link?.send(message), onError: report});
            this._launcher = new Launcher({send: message => this._link?.send(message), onError: report});
            this._reporter = new Reporter({send: message => this._link?.send(message), onError: report});
            this._reporter.enable();
            this._trigger = new TriggerControl({send: message => this._link?.send(message), onError: report});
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
        // The grab first: it must go whatever happens with the rest.
        try {
            this._trigger?.disable();
        } catch (error) {
            report(error);
        }
        this._trigger = null;
        // Then the menus, which hold a grab of the shell.
        try {
            this._menus?.clear();
        } catch (error) {
            report(error);
        }
        this._menus = null;
        this._selection?.clear();
        this._selection = null;
        this._launcher = null;
        try {
            this._overlay?.clear();
        } catch (error) {
            report(error);
        }
        this._overlay = null;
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
