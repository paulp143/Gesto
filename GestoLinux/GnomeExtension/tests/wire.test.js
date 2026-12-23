// The JavaScript side of the frozen lines in Tests/Fixtures/shell-wire.json (the Swift side is
// ShellWireContractTests): the extension writes the shell lines and reads the daemon lines.

import GLib from 'gi://GLib';
import Gio from 'gi://Gio';

import * as Wire from '../lib/logic/wire.js';
import {assert, assertEqual, test} from './harness.js';

const fixturePath = Gio.File.new_for_uri(import.meta.url).get_parent()
    .resolve_relative_path('../../Tests/Fixtures/shell-wire.json').get_path();
const fixture = JSON.parse(new TextDecoder().decode(GLib.file_get_contents(fixturePath)[1]));
const encoder = new TextEncoder();

test('the limits match the fixture', () => {
    assertEqual(Wire.PROTOCOL_VERSION, fixture.protocolVersion, 'protocol version');
    assertEqual(Wire.MAXIMUM_LINE_BYTES, fixture.maximumLineBytes, 'line limit');
    assertEqual(Wire.MAXIMUM_SELECTION_BYTES, fixture.maximumSelectionBytes, 'selection limit');
});

test('every shell message is written as the frozen line', () => {
    assert(fixture.shellToDaemon.length > 0, 'the fixture has no shell lines');
    for (const entry of fixture.shellToDaemon)
        assertEqual(Wire.encodeShellMessage(entry.message), `${entry.line}\n`, entry.name);
});

test('every daemon line is read as the frozen message', () => {
    assert(fixture.daemonToShell.length > 0, 'the fixture has no daemon lines');
    for (const entry of fixture.daemonToShell)
        assertEqual(Wire.decodeDaemonMessage(entry.line), entry.message, entry.name);
});

test('damaged daemon lines are dropped', () => {
    for (const line of fixture.invalidDaemonLines)
        assertEqual(Wire.decodeDaemonMessage(line), null, JSON.stringify(line));
});

/** The one line `hex` holds, split from its bytes as the connection does it. */
function rawLine(hex) {
    const bytes = Uint8Array.from(hex.match(/../g), pair => parseInt(pair, 16));
    const lines = new Wire.LineSplitter().push(bytes);
    assertEqual(lines.length, 1, 'one line');
    return lines[0];
}

test('raw daemon bytes are read like the daemon reads them', () => {
    assert(fixture.rawDaemonLines.length > 0, 'the fixture has no raw lines');
    for (const entry of fixture.rawDaemonLines)
        assertEqual(Wire.decodeDaemonMessage(rawLine(entry.hex)), entry.message, entry.name);
});

test('a missing value is written as an empty field', () => {
    assertEqual(Wire.encodeShellMessage(
        {type: 'focus', id: 1, normal: true, wmClass: null, sandboxId: undefined, gtkAppId: ''}),
    'focus\t1\t1\t\t\t\t\n', 'focus');
    assertEqual(Wire.encodeShellMessage({type: 'layout', name: 'us'}), 'layout\tus\t\n', 'layout');
    assertEqual(Wire.encodeShellMessage({type: 'selection', id: '1', text: null}), null, 'selection');
});

test('a number beyond 64 bits is dropped and an id keeps every digit', () => {
    assertEqual(Wire.decodeDaemonMessage('selection-read\t9223372036854775808'), null, 'overflow');
    assertEqual(Wire.decodeDaemonMessage('selection-read\t9007199254740993').id, '9007199254740993', 'digits');
});

test('a line above the limit is dropped', () => {
    const url = 'a'.repeat(Wire.MAXIMUM_LINE_BYTES);
    assertEqual(Wire.decodeDaemonMessage(`open-uri\t${url}`), null, 'long line');
});

test('a selection above the limit or empty is not written', () => {
    const tooLong = 'é'.repeat(Wire.MAXIMUM_SELECTION_BYTES / 2 + 1);
    assertEqual(Wire.encodeShellMessage({type: 'selection', id: '1', text: tooLong}), null, 'too long');
    assertEqual(Wire.encodeShellMessage({type: 'selection', id: '1', text: ''}), null, 'empty');
});

test('an unknown message is not written', () => {
    assertEqual(Wire.encodeShellMessage({type: 'search-files', query: 'x'}), null, 'unknown');
});

test('the splitter keeps a partial line and splits inside a character', () => {
    const splitter = new Wire.LineSplitter();
    const bytes = encoder.encode('layout\tü\t\nfocus-none\ntrig');
    assertEqual(splitter.push(bytes.slice(0, 8)), [], 'partial');
    assertEqual(splitter.push(bytes.slice(8)), ['layout\tü\t', 'focus-none'], 'rest');
    assertEqual(splitter.push(encoder.encode('ger-up\n')), ['trigger-up'], 'joined');
    assertEqual(splitter.hasDroppedLine, false, 'nothing dropped');
});

test('the splitter drops a line above the limit', () => {
    const splitter = new Wire.LineSplitter();
    const long = 'a'.repeat(Wire.MAXIMUM_LINE_BYTES + 1);
    assertEqual(splitter.push(encoder.encode(`${long}\nfocus-none\n`)), ['focus-none'], 'next line');
    assertEqual(splitter.hasDroppedLine, true, 'dropped');
});
