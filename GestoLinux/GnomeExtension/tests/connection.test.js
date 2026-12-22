// The connection logic of the extension against tests/headless/fake-daemon.js. It needs GLib and Gio only, so it
// runs without a GNOME Shell.

import GLib from 'gi://GLib';
import Gio from 'gi://Gio';

import {DaemonLink} from '../lib/connection.js';
import {assert, assertEqual, sleep, test, waitFor} from './harness.js';

const fakeDaemon = Gio.File.new_for_uri(import.meta.url).get_parent()
    .resolve_relative_path('headless/fake-daemon.js').get_path();
const mainHello = 'shell-hello\t1\tmain\t1.4.0\t46.0';
const probeHello = 'shell-hello\t1\tprobe\t1.4.0\t46.0';

/** A fake daemon as a process of its own; `lines` is what it reports. */
class FakeDaemon {
    constructor(socketPath, options = []) {
        this.lines = [];
        this._process = Gio.Subprocess.new(
            ['gjs', '-m', fakeDaemon, socketPath, ...options], Gio.SubprocessFlags.STDOUT_PIPE);
        this._output = new Gio.DataInputStream({base_stream: this._process.get_stdout_pipe()});
        this._read();
    }

    _read() {
        this._output.read_line_async(GLib.PRIORITY_DEFAULT, null, (stream, result) => {
            const [bytes] = stream.read_line_finish(result);
            if (bytes === null)
                return;
            this.lines.push(new TextDecoder().decode(bytes));
            this._read();
        });
    }

    /** The connections that sent `hello`. */
    connections(hello) {
        return this.lines.filter(line => line.endsWith(` ${hello}`)).map(line => line.split(' ')[0]);
    }

    isClosed(connection) {
        return this.lines.includes(`${connection} closed`);
    }

    stop() {
        this._process.force_exit();
        this._process.wait(null);
    }
}

async function withLink(body) {
    const directory = GLib.Dir.make_tmp('gesto-link-XXXXXX');
    const socketPath = GLib.build_filenamev([directory, 'gesto-shell.sock']);
    const errors = [];
    const messages = [];
    const link = new DaemonLink({
        socketPath,
        extensionVersion: '1.4.0',
        shellVersion: '46.0',
        onMessage: message => messages.push(message),
        onError: error => errors.push(error),
    });
    const daemons = [];
    const startDaemon = options => {
        const daemon = new FakeDaemon(socketPath, options);
        daemons.push(daemon);
        return daemon;
    };
    try {
        await body({link, startDaemon, messages});
        assertEqual(errors.map(error => error.message), [], 'errors in the link');
    } finally {
        link.disable();
        daemons.forEach(daemon => daemon.stop());
        GLib.unlink(socketPath);
        GLib.unlink(`${socketPath}.new`);
        GLib.rmdir(directory);
    }
}

async function isConnected(daemon, count = 1) {
    await waitFor(() => daemon.connections(mainHello).length >= count && daemon.connections(probeHello).length >= count,
        `main and probe hello ${count}`);
}

test('a daemon that starts later is found, main first', () => withLink(async ({link, startDaemon}) => {
    link.enable();
    await sleep(50);
    const daemon = startDaemon();
    await isConnected(daemon);
    assert(daemon.lines.findIndex(line => line.endsWith(mainHello)) <
        daemon.lines.findIndex(line => line.endsWith(probeHello)), 'main connects before probe');
}));

test('a restarted daemon is found again', () => withLink(async ({link, startDaemon}) => {
    const first = startDaemon();
    link.enable();
    await isConnected(first);
    first.stop();
    const second = startDaemon();
    await isConnected(second);
}));

test('disable closes both connections and enable opens them again', () => withLink(async ({link, startDaemon}) => {
    const daemon = startDaemon();
    link.enable();
    await isConnected(daemon);
    link.disable();
    await waitFor(() => daemon.isClosed(daemon.connections(mainHello)[0]) &&
        daemon.isClosed(daemon.connections(probeHello)[0]), 'both closed');
    link.enable();
    await isConnected(daemon, 2);
}));

test('a lost probe connection is opened again once', () => withLink(async ({link, startDaemon}) => {
    const daemon = startDaemon(['--drop-probes']);
    link.enable();
    await waitFor(() => daemon.connections(probeHello).length === 2, 'second probe hello');
    await sleep(200);
    assertEqual(daemon.connections(probeHello).length, 2, 'probe hellos');
    assertEqual(daemon.connections(mainHello).length, 1, 'main hellos');
    assert(!daemon.isClosed(daemon.connections(mainHello)[0]), 'the main connection stays');
}));

test('a rejected extension stays away until the next socket', () => withLink(async ({link, startDaemon}) => {
    const rejecting = startDaemon(['--reject']);
    link.enable();
    await waitFor(() => rejecting.isClosed('1'), 'closed after the reject');
    await sleep(200);
    assertEqual(rejecting.connections(mainHello).length, 1, 'main hellos');
    assertEqual(rejecting.connections(probeHello).length, 0, 'probe hellos');
    rejecting.stop();
    await isConnected(startDaemon());
}));

test('messages reach the handler and answers go back', () => withLink(async ({link, startDaemon, messages}) => {
    const daemon = startDaemon(['--send', 'hud-show']);
    link.enable();
    await waitFor(() => messages.length === 1, 'hud-show');
    assertEqual(messages[0], {type: 'hud-show'}, 'message');
    assert(link.send({type: 'focus-none'}), 'send');
    await waitFor(() => daemon.lines.includes(`${daemon.connections(mainHello)[0]} focus-none`), 'focus-none');
}));

test('without a daemon nothing is sent', () => withLink(async ({link}) => {
    link.enable();
    await sleep(50);
    assertEqual(link.send({type: 'focus-none'}), false, 'send');
}));
