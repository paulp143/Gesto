// What the reporter sends about the focused window and the keyboard layout: the messages, and only when something
// changed. There is deliberately no window title. No GNOME imports: gjs runs the tests without a shell.

export class ReportFilter {
    constructor() {
        this.reset();
    }

    /** Forgets what was sent, for a new connection. */
    reset() {
        this._focus = null;
        this._layout = null;
    }

    /**
     * `window` is `{id, normal, wmClass, instance, sandboxId, gtkAppId}`, or `null` without a focused one. The
     * message to send, or `null` if nothing changed.
     */
    focus(window) {
        const message = window === null ? {type: 'focus-none'} : {
            type: 'focus',
            id: window.id,
            normal: window.normal,
            wmClass: window.wmClass ?? '',
            instance: window.instance ?? '',
            sandboxId: window.sandboxId ?? '',
            gtkAppId: window.gtkAppId ?? '',
        };
        const key = JSON.stringify(message);
        if (key === this._focus)
            return null;
        this._focus = key;
        return message;
    }

    /** `id` is the active input source as XKB names it, such as `de` or `de+nodeadkeys`. */
    layout(id) {
        if (!id || id === this._layout)
            return null;
        this._layout = id;
        const [name, variant = ''] = id.split('+');
        return {type: 'layout', name, variant};
    }
}
