// Runs every test of the extension that needs no GNOME Shell: gjs -m tests/run-all.js
// scripts/ci/test-linux.sh gnome runs it in the Linux container.

import GLib from 'gi://GLib';
import System from 'system';

import {runTests} from './harness.js';
import './wire.test.js';
import './connection.test.js';
import './focus.test.js';
import './modifiers.test.js';
import './trigger-state.test.js';
import './geometry.test.js';
import './menu-state.test.js';
import './utf8-cut.test.js';
import './unredirect.test.js';
import './retirement.test.js';
import './replay.test.js';
import './selection-state.test.js';
import './uri.test.js';

const loop = new GLib.MainLoop(null, false);
let failures = 1;
runTests().then(count => {
    failures = count;
}).catch(error => {
    print(`the test run failed: ${error.message}`);
}).finally(() => loop.quit());
loop.run();
System.exit(failures === 0 ? 0 : 1);
