// Stands in for the daemon at the extension's socket; it never acts on anything. Used by run.sh and by
// tests/connection.test.js.
//
//   gjs -m fake-daemon.js <socket path> [--reject] [--drop-probes] [--drop-main-on <line>] [--send <line>]
//
// Like the daemon, it sets the socket up at <socket path>.new and renames it. It reports on standard output, one
// line each: "<connection> <received line>" and "<connection> closed". It answers a hello with shell-welcome.
//   --reject       answers every hello with shell-reject and disconnects
//   --drop-probes  disconnects a probe connection right after the welcome
//   --send <line>  sends this line on a main connection after the welcome
//   --drop-main-on <line>  disconnects the connection that sends this line

import GLib from 'gi://GLib';
import Gio from 'gi://Gio';

const [socketPath, ...options] = ARGV;
if (!socketPath)
    throw new Error('usage: gjs -m fake-daemon.js <socket path> [options]');
const reject = options.includes('--reject');
const dropProbes = options.includes('--drop-probes');
const valueOf = option => options.includes(option) ? options[options.indexOf(option) + 1] : null;
const lineToSend = valueOf('--send');
const lineThatDrops = valueOf('--drop-main-on');

const temporaryPath = `${socketPath}.new`;
GLib.unlink(temporaryPath);
const service = new Gio.SocketService();
service.add_address(Gio.UnixSocketAddress.new(temporaryPath), Gio.SocketType.STREAM, Gio.SocketProtocol.DEFAULT, null);
Gio.File.new_for_path(temporaryPath).move(
    Gio.File.new_for_path(socketPath), Gio.FileCopyFlags.OVERWRITE, null, null);

let count = 0;
const connections = new Set();

function write(connection, line) {
    connection.get_output_stream().write_all(new TextEncoder().encode(`${line}\n`), null);
}

function close(connection) {
    connection.get_socket().shutdown(true, true);
}

function handle(connection, id, line) {
    print(`${id} ${line}`);
    if (line === lineThatDrops) {
        close(connection);
        return;
    }
    const fields = line.split('\t');
    if (fields[0] !== 'shell-hello')
        return;
    if (reject) {
        write(connection, 'shell-reject\t1');
        close(connection);
        return;
    }
    write(connection, 'shell-welcome\t1');
    if (fields[2] === 'probe' && dropProbes)
        close(connection);
    else if (fields[2] === 'main' && lineToSend !== null)
        write(connection, lineToSend);
}

function read(connection, id, input) {
    input.read_line_async(GLib.PRIORITY_DEFAULT, null, (stream, result) => {
        let bytes = null;
        try {
            [bytes] = stream.read_line_finish(result);
        } catch {
            // A broken connection ends like a closed one.
        }
        if (bytes === null) {
            print(`${id} closed`);
            connections.delete(connection);
            return;
        }
        try {
            handle(connection, id, new TextDecoder().decode(bytes));
        } catch {
            // The peer went away while it was answered.
        }
        read(connection, id, stream);
    });
}

service.connect('incoming', (_service, connection) => {
    count += 1;
    connections.add(connection);
    read(connection, count, new Gio.DataInputStream({base_stream: connection.get_input_stream()}));
    return true;
});
service.start();
new GLib.MainLoop(null, false).run();
