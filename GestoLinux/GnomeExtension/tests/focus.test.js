// What the reporter of the extension sends: only changes, and never a window title.

import {ReportFilter} from '../lib/logic/focus.js';
import {encodeShellMessage} from '../lib/logic/wire.js';
import {assertEqual, test} from './harness.js';

const code = {id: 5, normal: true, wmClass: 'Code', instance: 'code', sandboxId: null, gtkAppId: null};

test('a focused window is reported once, with empty fields for what it does not name', () => {
    const filter = new ReportFilter();
    const message = filter.focus(code);
    assertEqual(encodeShellMessage(message), 'focus\t5\t1\tCode\tcode\t\t\n', 'line');
    assertEqual(filter.focus({...code}), null, 'the same again');
});

test('a changed identifier, window or kind is reported again', () => {
    const filter = new ReportFilter();
    filter.focus(code);
    for (const change of [{id: 6}, {normal: false}, {wmClass: 'code-url-handler'}, {instance: 'other'},
        {sandboxId: 'org.example'}, {gtkAppId: 'org.example'}])
        assertEqual(filter.focus({...code, ...change})?.type, 'focus', JSON.stringify(change));
});

test('no focus is reported once, the first time too', () => {
    const filter = new ReportFilter();
    assertEqual(filter.focus(null), {type: 'focus-none'}, 'first');
    assertEqual(filter.focus(null), null, 'again');
    assertEqual(filter.focus(code)?.type, 'focus', 'a window');
    assertEqual(filter.focus(null), {type: 'focus-none'}, 'gone');
});

test('a title in the window is not sent', () => {
    const message = new ReportFilter().focus({...code, title: 'secret'});
    assertEqual(Object.values(message).includes('secret'), false, 'title');
});

test('the layout is split into its name and variant and reported on change', () => {
    const filter = new ReportFilter();
    assertEqual(filter.layout('de+nodeadkeys'), {type: 'layout', name: 'de', variant: 'nodeadkeys'}, 'variant');
    assertEqual(filter.layout('de+nodeadkeys'), null, 'again');
    assertEqual(filter.layout('us'), {type: 'layout', name: 'us', variant: ''}, 'plain');
    assertEqual(filter.layout(null), null, 'unknown');
    assertEqual(filter.layout(''), null, 'empty');
});

test('a new connection gets everything again', () => {
    const filter = new ReportFilter();
    filter.focus(code);
    filter.layout('de');
    filter.reset();
    assertEqual(filter.focus(code)?.type, 'focus', 'focus');
    assertEqual(filter.layout('de')?.type, 'layout', 'layout');
});
