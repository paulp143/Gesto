// Which addresses the extension opens. No GNOME imports; lib/launcher.js opens them.

/** `true` for a web address: the scheme is http or https, in any case. Everything else is never opened. */
export function isWebAddress(url) {
    return typeof url === 'string' && /^https?:\/\//i.test(url);
}
