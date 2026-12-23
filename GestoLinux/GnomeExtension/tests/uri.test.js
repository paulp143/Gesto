// Which addresses the extension opens: only web addresses.

import {isWebAddress} from '../lib/logic/uri.js';
import {assert, test} from './harness.js';

test('http and https addresses are opened, in any case', () => {
    for (const url of ['https://example.org/?q=a', 'http://example.org', 'HTTPS://EXAMPLE.ORG', 'Http://example.org/x'])
        assert(isWebAddress(url), url);
});

test('every other scheme and anything that is no address is refused', () => {
    for (const url of [
        '', 'file:///etc/passwd', 'javascript:alert(1)', 'ftp://example.org', 'data:text/html,a', 'mailto:a@example.org',
        'x-scheme-handler://a', '//example.org', 'example.org', 'httpx://example.org', 'https:/example.org',
        ' https://example.org', '\nhttps://example.org', 'view-source:https://example.org', 'about:blank',
    ])
        assert(!isWebAddress(url), JSON.stringify(url));
});

test('a value that is no text is refused', () => {
    for (const url of [undefined, null, 5, {}])
        assert(!isWebAddress(url), String(url));
});
