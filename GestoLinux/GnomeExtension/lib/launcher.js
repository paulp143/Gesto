// Opens what the search menu asks for: a finished web address in the default browser, or a new window of Files. The
// daemon has built and checked the address; only http and https are opened here as well. The address is never logged.

import Gio from 'gi://Gio';
import Shell from 'gi://Shell';

import {isWebAddress} from './logic/uri.js';

const FILES_APP = 'org.gnome.Nautilus.desktop';

export class Launcher {
    /** `send(message)` sends to the daemon over the main connection. */
    constructor({send, onError}) {
        this._send = send;
        this._onError = onError;
    }

    handle(message) {
        if (message.type === 'open-uri')
            this._openAddress(message.url);
        else if (message.type === 'launch-files')
            this._openFiles();
    }

    _openAddress(url) {
        const failed = () => this._send({type: 'uri-launch-failed'});
        try {
            if (!isWebAddress(url)) {
                failed();
                return;
            }
            Gio.AppInfo.launch_default_for_uri_async(url, global.create_app_launch_context(0, -1), null,
                (_source, result) => {
                    try {
                        Gio.AppInfo.launch_default_for_uri_finish(result);
                    } catch {
                        // The message of this error would carry the address.
                        failed();
                    }
                });
        } catch (error) {
            this._onError(error);
            failed();
        }
    }

    _openFiles() {
        try {
            const app = Shell.AppSystem.get_default().lookup_app(FILES_APP);
            if (app !== null) {
                app.open_new_window(-1);
                return;
            }
        } catch (error) {
            this._onError(error);
        }
        this._send({type: 'files-launch-failed'});
    }
}
