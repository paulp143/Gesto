// A minimal test harness for gjs: the image has no test framework, and the project adds no dependency for one.

import GLib from 'gi://GLib';

const tests = [];

export function test(name, body) {
    tests.push({name, body});
}

export function assert(condition, message) {
    if (!condition)
        throw new Error(message);
}

/** Deep equality of plain data; the order of object keys does not matter. */
export function assertEqual(actual, expected, message) {
    assert(isEqual(actual, expected), `${message}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
}

function isEqual(a, b) {
    if (a === b)
        return true;
    if (a === null || b === null || typeof a !== 'object' || typeof b !== 'object')
        return false;
    const keys = Object.keys(a);
    return Array.isArray(a) === Array.isArray(b) && keys.length === Object.keys(b).length &&
        keys.every(key => Object.prototype.hasOwnProperty.call(b, key) && isEqual(a[key], b[key]));
}

export function sleep(milliseconds) {
    return new Promise(resolve => {
        GLib.timeout_add(GLib.PRIORITY_DEFAULT, milliseconds, () => {
            resolve();
            return GLib.SOURCE_REMOVE;
        });
    });
}

/** Waits until `condition` holds; fails after five seconds. */
export async function waitFor(condition, message) {
    for (let waited = 0; waited < 5000; waited += 10) {
        if (condition())
            return;
        await sleep(10);
    }
    throw new Error(`timed out: ${message}`);
}

/** Runs every registered test in order and resolves to the number of failures. */
export async function runTests() {
    let failures = 0;
    for (const {name, body} of tests) {
        try {
            await body();
            print(`ok    ${name}`);
        } catch (error) {
            failures += 1;
            print(`FAIL  ${name}\n      ${error.message}\n${error.stack}`);
        }
    }
    print(`${tests.length} tests, ${failures} failures`);
    return failures;
}
