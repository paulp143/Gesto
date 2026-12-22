// Where the overlays of a stroke go, and the pieces of its line. No GNOME imports: gjs runs the tests without a shell.
// All coordinates are stage coordinates, y down.

/** As OverlayPlacement of GestoCore, in logical pixels: both grow with the scale factor of the shell. */
export const MARGIN = 24;
export const POINTER_OFFSET = 24;
/** The line never has more actors; spike S6 measured the frame times with this many. */
export const MAXIMUM_SEGMENTS = 512;
const PERMILLE = 1000;
const BOTTOM_CENTER = {x: 500, y: 1000};

/**
 * The top left corner of an overlay of `size` in the work `area` of a monitor, the same as `OverlayPlacement.origin`
 * of GestoCore: a screen position selects a point in the free room inside the margin, the pointer anchor sits right of
 * and below `pointer` (`[x, y]`, or `null` for bottom center).
 */
export function overlayOrigin(anchor, size, pointer, area, scale) {
    const margin = MARGIN * scale;
    const fixed = point => [
        area.x + margin + point.x / PERMILLE * (area.width - 2 * margin - size.width),
        area.y + margin + point.y / PERMILLE * (area.height - 2 * margin - size.height),
    ];
    let raw;
    if (anchor.mode === 'screen')
        raw = fixed(anchor);
    else if (pointer !== null)
        raw = pointer.map(value => value + POINTER_OFFSET * scale);
    else
        raw = fixed(BOTTOM_CENTER);
    const clamp = (value, start, free) => Math.floor(Math.min(Math.max(value, start), start + Math.max(0, free)));
    return [clamp(raw[0], area.x, area.width - size.width), clamp(raw[1], area.y, area.height - size.height)];
}

/** The index of the monitor under the point, the first one outside all of them. */
export function monitorAt(monitors, x, y) {
    const index = monitors.findIndex(monitor => x >= monitor.x && x < monitor.x + monitor.width &&
        y >= monitor.y && y < monitor.y + monitor.height);
    return Math.max(index, 0);
}

/** The line of one stroke as a chain of rotated bars, one for every new pointer position. */
export class TrailPath {
    constructor() {
        this._last = [0, 0];
        this._count = 0;
    }

    begin(x, y) {
        this._last = [x, y];
        this._count = 0;
    }

    /**
     * The bar from the last position to this one, `null` without movement: where it starts, how long and high it is,
     * its angle in degrees around the pivot (a fraction of the length, the middle of the height), and which of the
     * `MAXIMUM_SEGMENTS` actors shows it. Both ends reach half the line width further, for round caps.
     */
    add(x, y, width) {
        const [fromX, fromY] = this._last;
        const distance = Math.hypot(x - fromX, y - fromY);
        if (distance === 0)
            return null;
        this._last = [x, y];
        const slot = this._count % MAXIMUM_SEGMENTS;
        this._count += 1;
        const length = distance + width;
        return {
            slot, x: fromX - width / 2, y: fromY - width / 2, length, height: width,
            angle: Math.atan2(y - fromY, x - fromX) * 180 / Math.PI, pivotX: width / 2 / length,
        };
    }
}
