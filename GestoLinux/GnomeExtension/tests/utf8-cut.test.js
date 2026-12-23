// The selected text is cut to its limit at a character, never inside one.

import {cutToBytes} from '../lib/logic/utf8-cut.js';
import {assertEqual, test} from './harness.js';

test('text within the limit stays as it is', () => {
    assertEqual(cutToBytes('gesture', 7), 'gesture', 'exact fit');
    assertEqual(cutToBytes('Grüße', 100), 'Grüße', 'umlauts');
    assertEqual(cutToBytes('', 4), '', 'empty');
});

test('a character that does not fit is left out whole', () => {
    assertEqual(cutToBytes('gesture', 4), 'gest', 'ascii');
    assertEqual(cutToBytes('aß', 2), 'a', 'two bytes');
    assertEqual(cutToBytes('a€b', 3), 'a', 'three bytes');
    assertEqual(cutToBytes('a😀b', 4), 'a', 'a surrogate pair stays together');
    assertEqual(cutToBytes('a😀b', 5), 'a😀', 'and fits whole');
});

test('the limit counts bytes, not characters', () => {
    assertEqual(cutToBytes('ü'.repeat(3000), 4096).length, 2048, 'two bytes each');
});
