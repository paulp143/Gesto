// The line protocol between the daemon and the extension, protocol 1: the JavaScript side of ShellWireFormat.swift.
// Both are tested against Tests/Fixtures/shell-wire.json. One message per line, fields separated by a tab, text
// fields escaped. No GNOME imports: gjs runs the tests without a shell.
//
// A message is a plain object with a `type`, the line's first field. Request ids stay strings, so a 64-bit id of
// the daemon comes back digit for digit.

export const PROTOCOL_VERSION = 1;
export const MAXIMUM_LINE_BYTES = 16384;
/** Longest selected text in UTF-8 bytes; escaping at most doubles it, so it fits the line limit. */
export const MAXIMUM_SELECTION_BYTES = 4096;

const MAXIMUM_SEARCH_ROWS = 16;
const MAXIMUM_FUNCTION_ROWS = 20;
const MAXIMUM_PERMILLE = 1000;
/** The arrow sizes of `trail-effects`, as `TrailEffectsMessage.arrowPercentRange`. */
const MINIMUM_ARROW_PERCENT = 50;
const MAXIMUM_ARROW_PERCENT = 200;
const MAXIMUM_TRAIL_WIDTH = 32;
const MAXIMUM_KEY_CODE = 767;
const MODIFIER_MASK = 15;
const LARGEST_ID = '9223372036854775807';

const encoder = new TextEncoder();
// Not Object.hasOwn: gjs 1.72 of the test image does not have it yet.
const has = (object, key) => Object.prototype.hasOwnProperty.call(object, key);

// Reading

/** `line` without its newline. `null` for anything damaged or unknown: it is dropped, never guessed. */
export function decodeDaemonMessage(line) {
    if (encoder.encode(line).length > MAXIMUM_LINE_BYTES)
        return null;
    const [type, ...fields] = line.split('\t');
    if (!has(decoders, type))
        return null;
    const message = decoders[type](fields);
    // A decoder gives null, or an object whose every value was read.
    if (message === null || Object.values(message).includes(null))
        return null;
    return {type, ...message};
}

const empty = fields => fields.length === 0 ? {} : null;
const single = (name, read) => fields => fields.length === 1 ? {[name]: read(fields[0])} : null;
const maskQuestion = fields => fields.length === 2 ? {id: identifier(fields[0]), mask: mask(fields[1])} : null;

const decoders = {
    'shell-welcome': single('protocol', number),
    'shell-reject': single('protocol', number),
    'modifiers-query': maskQuestion,
    'modifiers-wait': maskQuestion,
    'modifiers-wait-cancel': single('id', identifier),
    'trigger-watch': triggerWatch,
    'trigger-replay': empty,
    'selection-read': single('id', identifier),
    'search-menu-show': searchMenu,
    'search-menu-hide': empty,
    'open-uri': single('url', nonEmptyText),
    'hud-show': empty,
    'hud-update': fields => fields.length === 2 ? {arrows: text(fields[0]), label: text(fields[1])} : null,
    'hud-hide': empty,
    'hud-text': fields => fields.length === 2 ? {text: text(fields[0]), milliseconds: number(fields[1])} : null,
    'help-bar': helpBar,
    'help-bar-hide': empty,
    'stroke-begin': empty,
    'trail-point': empty,
    'overlay-style': overlayStyle,
    'trail-effects': trailEffects,
    'function-menu-open': functionMenu,
    'function-menu-close': empty,
    'launch-files': empty,
};

function triggerWatch(fields) {
    if (fields.length !== 3)
        return null;
    const [kind, code, keys] = [fields[0], number(fields[1]), mask(fields[2])];
    if (code === null || keys === null)
        return null;
    const valid = (kind === 'none' && code === 0 && keys === 0) ||
        (kind === 'key' && code >= 1 && code <= MAXIMUM_KEY_CODE) ||
        (kind === 'modifiers' && code === 0 && keys !== 0);
    return valid ? {kind, code, mask: keys} : null;
}

function searchMenu(fields) {
    const titles = fields.slice(1).map(nonEmptyText);
    if (titles.length < 1 || titles.length > MAXIMUM_SEARCH_ROWS || titles.includes(null))
        return null;
    return {id: identifier(fields[0]), titles};
}

function helpBar(fields) {
    if (fields.length < 2 || fields.length % 2 !== 0)
        return null;
    const rows = [];
    for (let index = 2; index < fields.length; index += 2) {
        const [arrows, label] = [text(fields[index]), text(fields[index + 1])];
        if (arrows === null || label === null)
            return null;
        rows.push({arrows, label});
    }
    return {title: text(fields[0]), seconds: number(fields[1]), rows};
}

/** Glow and arrow of the line; an extension that does not know this message keeps drawing as before. */
function trailEffects(fields) {
    if (fields.length !== 3)
        return null;
    const [glow, arrow] = [boolean(fields[0]), boolean(fields[1])];
    const arrowPercent = number(fields[2]);
    if (arrowPercent === null || arrowPercent < MINIMUM_ARROW_PERCENT || arrowPercent > MAXIMUM_ARROW_PERCENT)
        return null;
    return {glow, arrow, arrowPercent};
}

/** `null` for anything but '1' and '0'. */
const boolean = field => field === '1' ? true : field === '0' ? false : null;

function overlayStyle(fields) {
    if (fields.length !== 8)
        return null;
    const hud = anchor(...fields.slice(0, 3));
    const helpBarAnchor = anchor(...fields.slice(3, 6));
    const width = number(fields[6]);
    const color = fields[7] === 'accent' || /^[0-9A-Fa-f]{6}$/.test(fields[7]) ? fields[7].toUpperCase() : null;
    if (width === null || width < 1 || width > MAXIMUM_TRAIL_WIDTH)
        return null;
    return {hud, helpBar: helpBarAnchor, width, color: color === 'ACCENT' ? 'accent' : color};
}

/** A pointer anchor needs numbers in range too, so a damaged line is not half read. */
function anchor(mode, xField, yField) {
    const [x, y] = [number(xField), number(yField)];
    if (x === null || y === null || x > MAXIMUM_PERMILLE || y > MAXIMUM_PERMILLE)
        return null;
    if (mode === 'pointer')
        return {mode, x: 0, y: 0};
    return mode === 'screen' ? {mode, x, y} : null;
}

function functionMenu(fields) {
    const rowCount = (fields.length - 1) / 3;
    if (!Number.isInteger(rowCount) || rowCount < 1 || rowCount > MAXIMUM_FUNCTION_ROWS)
        return null;
    const items = [];
    for (let index = 1; index < fields.length; index += 3) {
        const item = {icon: text(fields[index]), title: nonEmptyText(fields[index + 1]), shortcut: text(fields[index + 2])};
        if (Object.values(item).includes(null))
            return null;
        items.push(item);
    }
    return {menuId: number(fields[0]), items};
}

/** A non-negative number that JavaScript holds exactly. */
function number(field) {
    const value = /^[0-9]+$/.test(field) ? Number(field) : NaN;
    return Number.isSafeInteger(value) ? value : null;
}

/** A request id of the daemon (a 64-bit number), kept as its digits. */
function identifier(field) {
    if (!/^[0-9]+$/.test(field))
        return null;
    const digits = field.replace(/^0+(?=.)/, '');
    const fits = digits.length < LARGEST_ID.length || (digits.length === LARGEST_ID.length && digits <= LARGEST_ID);
    return fits ? digits : null;
}

function mask(field) {
    const value = number(field);
    return value !== null && value <= MODIFIER_MASK ? value : null;
}

/** `null` for an escape other than `\\`, `\t`, `\n` or a trailing backslash. */
function text(field) {
    let valid = true;
    const result = field.replace(/\\(.?)/gs, (_match, escaped) => {
        if (escaped === '\\')
            return '\\';
        if (escaped === 't')
            return '\t';
        if (escaped === 'n')
            return '\n';
        valid = false;
        return '';
    });
    return valid ? result : null;
}

function nonEmptyText(field) {
    const value = text(field);
    return value === '' ? null : value;
}

// Writing

/** A missing value (`null`, `undefined`) is an empty field, never the word. */
function escape(value) {
    return String(value ?? '').replace(/\\/g, '\\\\').replace(/\t/g, '\\t').replace(/\n/g, '\\n');
}

const flag = value => value ? '1' : '0';

const encoders = {
    'shell-hello': m => [m.protocol, m.role, escape(m.extensionVersion), escape(m.shellVersion)],
    'focus': m => [m.id, flag(m.normal), ...[m.wmClass, m.instance, m.sandboxId, m.gtkAppId].map(escape)],
    'focus-none': () => [],
    'layout': m => [escape(m.name), escape(m.variant)],
    'modifiers-match': m => [m.id, flag(m.matches)],
    'modifiers-released': m => [m.id],
    'trigger-down': () => [],
    'trigger-up': () => [],
    'trigger-unavailable': () => [],
    'selection': m => {
        const length = encoder.encode(m.text ?? '').length;
        return length > 0 && length <= MAXIMUM_SELECTION_BYTES ? [m.id, escape(m.text)] : null;
    },
    'selection-none': m => [m.id],
    'search-menu-choose': m => [m.id, m.row],
    'search-menu-closed': m => [m.id],
    'uri-launch-failed': () => [],
    'function-menu-choose': m => [m.menuId, m.row],
    'files-launch-failed': () => [],
};

/** One line with its newline; `null` for an unknown message or a selection that does not fit. */
export function encodeShellMessage(message) {
    if (!has(encoders, message.type))
        return null;
    const fields = encoders[message.type](message);
    return fields === null ? null : `${[message.type, ...fields].join('\t')}\n`;
}

// Framing

/**
 * Splits a byte stream into lines without their newline. A line longer than `MAXIMUM_LINE_BYTES` is dropped, and
 * `hasDroppedLine` tells the receiver, which ends the connection then.
 */
export class LineSplitter {
    constructor() {
        this.hasDroppedLine = false;
        this._pending = [];
        this._isDiscarding = false;
        // A byte order mark stays in the line, as on the daemon's side, and makes it an unknown kind.
        this._decoder = new TextDecoder('utf-8', {ignoreBOM: true});
    }

    /** The lines completed by `bytes` (a Uint8Array). */
    push(bytes) {
        const lines = [];
        for (const byte of bytes) {
            if (byte === 0x0a) {
                if (!this._isDiscarding)
                    lines.push(this._decode(this._pending));
                this._isDiscarding = false;
                this._pending = [];
            } else if (!this._isDiscarding) {
                if (this._pending.length >= MAXIMUM_LINE_BYTES) {
                    this._isDiscarding = true;
                    this.hasDroppedLine = true;
                    this._pending = [];
                } else {
                    this._pending.push(byte);
                }
            }
        }
        return lines;
    }

    _decode(bytes) {
        // gjs 1.72 drops a leading byte order mark even with ignoreBOM, so it is put back by hand.
        const hasMark = bytes[0] === 0xef && bytes[1] === 0xbb && bytes[2] === 0xbf;
        const text = this._decoder.decode(new Uint8Array(hasMark ? bytes.slice(3) : bytes));
        return hasMark ? `\ufeff${text}` : text;
    }
}
