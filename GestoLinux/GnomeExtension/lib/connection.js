// The extension's connections to the daemon: a main connection for every message and a probe connection for the
// modifier queries of the daemon's input reader. GLib and Gio only, so tests/connection.test.js runs it without a
// GNOME Shell.
//
// Nothing here blocks the shell, and there are no timers: while no daemon listens, a file monitor waits for the
// daemon to create its socket. A daemon that keeps running but drops the main connection (say, because the socket
// was full) makes no new socket, so then the link connects again once by itself.

import GLib from 'gi://GLib';
import Gio from 'gi://Gio';

import {LineSplitter, PROTOCOL_VERSION, decodeDaemonMessage, encodeShellMessage} from './logic/wire.js';

/** One connection. `handlers`: `opened()`, `line(text)`, `closed()` (not after `close()`), `error(error)`. */
class Channel {
    constructor(handlers) {
        this._handlers = handlers;
        this._cancellable = new Gio.Cancellable();
        this._connection = null;
        this._splitter = new LineSplitter();
        this._isClosed = false;
    }

    open(socketPath) {
        new Gio.SocketClient().connect_async(
            Gio.UnixSocketAddress.new(socketPath), this._cancellable,
            (client, result) => this._guard(() => {
                let connection;
                try {
                    connection = client.connect_finish(result);
                } catch {
                    // Nobody listens.
                    this._end();
                    return;
                }
                if (this._isClosed) {
                    connection.close(null);
                    return;
                }
                this._connection = connection;
                this._handlers.opened();
                this._read();
            }));
    }

    /** `false` if the line did not go out as a whole; the connection is closed then. */
    send(line) {
        if (this._isClosed || this._connection === null)
            return false;
        const bytes = new TextEncoder().encode(line);
        let written = 0;
        try {
            written = this._connection.get_socket().send_with_blocking(bytes, false, null);
        } catch {
            // Full or gone: both end the connection.
        }
        if (written === bytes.length)
            return true;
        this._end();
        return false;
    }

    close() {
        if (this._isClosed)
            return;
        this._isClosed = true;
        this._cancellable.cancel();
        if (this._connection === null)
            return;
        try {
            this._connection.get_socket().shutdown(true, true);
            this._connection.close(null);
        } catch {
            // The peer was faster.
        }
        this._connection = null;
    }

    _read() {
        if (this._isClosed)
            return;
        this._connection.get_input_stream().read_bytes_async(
            4096, GLib.PRIORITY_DEFAULT, this._cancellable,
            (stream, result) => this._guard(() => {
                if (this._isClosed)
                    return;
                let bytes;
                try {
                    bytes = stream.read_bytes_finish(result).toArray();
                } catch {
                    this._end();
                    return;
                }
                if (bytes.length === 0) {
                    this._end();
                    return;
                }
                for (const line of this._splitter.push(bytes)) {
                    if (this._isClosed)
                        return;
                    this._handlers.line(line);
                }
                if (this._splitter.hasDroppedLine)
                    this._end();
                else
                    this._read();
            }));
    }

    _end() {
        if (this._isClosed)
            return;
        this.close();
        this._handlers.closed();
    }

    /** No error may reach the shell: report it and give the connection up. */
    _guard(body) {
        try {
            body();
        } catch (error) {
            this._handlers.error(error);
            this._end();
        }
    }
}

/**
 * A dropped main connection is opened again at once only if it was welcomed at least this long ago, in the
 * microseconds of `GLib.get_monotonic_time()`. A younger one would let a daemon that keeps dropping it loop.
 */
const MINIMUM_AGE_FOR_RECONNECT = 5 * 1000000;

export class DaemonLink {
    /**
     * `onMessage(message, reply)` gets every message of the daemon except the handshake, and `reply` answers on the
     * connection it came from; `onConnected()` runs after every welcome of the main connection, `onDisconnected()`
     * when a welcomed one ends; `onError(error)` gets every error inside a callback. `now` gives monotonic
     * microseconds; tests replace it.
     */
    constructor({socketPath, extensionVersion, shellVersion, onMessage = () => {}, onConnected = () => {},
        onDisconnected = () => {}, onError, now = () => GLib.get_monotonic_time()}) {
        this._onConnected = onConnected;
        this._onDisconnected = onDisconnected;
        this._now = now;
        this._welcomedAt = 0;
        this._socketPath = socketPath;
        this._extensionVersion = extensionVersion;
        this._shellVersion = shellVersion;
        this._onMessage = onMessage;
        this._onError = onError;
        this._monitor = null;
        this._monitorId = 0;
        this._main = null;
        this._isWelcomed = false;
        this._probe = null;
        this._hasReopenedProbe = false;
    }

    enable() {
        this._monitor = Gio.File.new_for_path(this._socketPath).monitor_file(Gio.FileMonitorFlags.NONE, null);
        // The daemon renames a finished socket to this path, which shows as CREATED.
        this._monitorId = this._monitor.connect('changed', (_monitor, _file, _other, event) => {
            if (event !== Gio.FileMonitorEvent.CREATED)
                return;
            try {
                this._connect();
            } catch (error) {
                this._onError(error);
                this._drop();
            }
        });
        this._connect();
    }

    disable() {
        if (this._monitor !== null) {
            this._monitor.disconnect(this._monitorId);
            this._monitor.cancel();
            this._monitor = null;
        }
        this._drop();
    }

    /** Sends a shell message over the main connection; `false` without a welcomed one. */
    send(message) {
        const line = encodeShellMessage(message);
        return line !== null && this._isWelcomed && this._main.send(line);
    }

    _drop() {
        const wasWelcomed = this._isWelcomed;
        this._isWelcomed = false;
        this._main?.close();
        this._main = null;
        this._probe?.close();
        this._probe = null;
        if (wasWelcomed)
            this._onDisconnected();
    }

    /** Passes a message on with the way to answer it on `channel`. */
    _deliver(message, channel) {
        this._onMessage(message, answer => {
            const line = encodeShellMessage(answer);
            return line !== null && channel.send(line);
        });
    }

    _connect() {
        this._drop();
        this._hasReopenedProbe = false;
        const channel = new Channel({
            opened: () => channel.send(this._hello('main')),
            line: line => this._onMainLine(line),
            closed: () => this._onMainClosed(),
            error: this._onError,
        });
        this._main = channel;
        channel.open(this._socketPath);
    }

    _connectProbe() {
        const channel = new Channel({
            opened: () => channel.send(this._hello('probe')),
            line: line => {
                const message = decodeDaemonMessage(line);
                if (message !== null && message.type !== 'shell-welcome' && message.type !== 'shell-reject')
                    this._deliver(message, channel);
            },
            closed: () => {
                this._probe = null;
                // Once per main connection, so a daemon that keeps dropping it cannot make a loop.
                if (!this._hasReopenedProbe) {
                    this._hasReopenedProbe = true;
                    this._connectProbe();
                }
            },
            error: this._onError,
        });
        this._probe = channel;
        channel.open(this._socketPath);
    }

    /** The daemon ended the connection, or it broke; a reject goes through `_drop` and is never tried again. */
    _onMainClosed() {
        const wasEstablished = this._isWelcomed && this._now() - this._welcomedAt >= MINIMUM_AGE_FOR_RECONNECT;
        if (wasEstablished)
            this._connect();
        else
            this._drop();
    }

    _onMainLine(line) {
        const message = decodeDaemonMessage(line);
        if (this._isWelcomed) {
            if (message !== null)
                this._deliver(message, this._main);
        } else if (message?.type === 'shell-welcome' && message.protocol === PROTOCOL_VERSION) {
            this._isWelcomed = true;
            this._welcomedAt = this._now();
            this._connectProbe();
            this._onConnected();
        } else {
            // A reject, or a daemon that does not greet: nothing more until a new socket or enable().
            this._drop();
        }
    }

    _hello(role) {
        return encodeShellMessage({
            type: 'shell-hello',
            protocol: PROTOCOL_VERSION,
            role,
            extensionVersion: this._extensionVersion,
            shellVersion: this._shellVersion,
        });
    }
}
