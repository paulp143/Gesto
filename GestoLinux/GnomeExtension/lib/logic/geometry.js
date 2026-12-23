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

/** As `TrailArrow` of GestoCore: the path length that gives the direction, and the straight distance it needs. */
const HEADING_ARC = 12;
const MINIMUM_FIRST_CHORD = 9;
const MINIMUM_CHORD = 5;
const MAXIMUM_LOOKBACK = 64;
/** Points closer than this are not stored (`StrokeTrail.defaultMinimumDistance`). */
const MINIMUM_DISTANCE = 3;
const HALF_WIDTH_RATIO = 0.65;

/** `[dx, dy]` from the point `HEADING_ARC` back along the line to the last point, `null` if too close. */
function measuredHeading(points, minimumChord) {
    const last = points.length - 1;
    const [tipX, tipY] = points[last];
    let travelled = 0;
    for (let index = last; index > 0 && last - index < MAXIMUM_LOOKBACK; index -= 1) {
        const [nearX, nearY] = points[index];
        const [dx, dy] = [points[index - 1][0] - nearX, points[index - 1][1] - nearY];
        const segment = Math.hypot(dx, dy);
        if (travelled + segment >= HEADING_ARC) {
            const fraction = segment > 0 ? (HEADING_ARC - travelled) / segment : 0;
            const chordX = tipX - (nearX + dx * fraction);
            const chordY = tipY - (nearY + dy * fraction);
            const chord = Math.hypot(chordX, chordY);
            return chord >= minimumChord ? [chordX / chord, chordY / chord] : null;
        }
        travelled += segment;
    }
    return null;
}

/**
 * The arrow lying on the live tip of `points` (`[[x, y], …]`), the same as `TrailArrow` of GestoCore. The heading of
 * the arrow before (`previousHeading`, `null` at the start of a stroke) stays while no new one can be measured;
 * `null` without both.
 */
export function trailArrow(points, lineWidth, scale, previousHeading) {
    if (points.length < 2)
        return null;
    const minimumChord = previousHeading === null ? MINIMUM_FIRST_CHORD : MINIMUM_CHORD;
    const heading = measuredHeading(points, minimumChord) ?? previousHeading;
    if (heading === null)
        return null;
    const [ux, uy] = heading;
    const [lastX, lastY] = points[points.length - 1];
    const length = Math.max(12, 3.5 * lineWidth) * scale;
    const half = length * HALF_WIDTH_RATIO;
    // One line width ahead, so the round end of the line stays inside the arrow.
    const tip = [lastX + ux * lineWidth, lastY + uy * lineWidth];
    const [baseX, baseY] = [tip[0] - ux * length, tip[1] - uy * length];
    return {
        heading,
        tip,
        baseLeft: [baseX - uy * half, baseY + ux * half],
        baseRight: [baseX + uy * half, baseY - ux * half],
        angle: Math.atan2(uy, ux) * 180 / Math.PI,
        length,
    };
}

/**
 * The line of a stroke with an arrow on its tip: every point gets its bar at once, the arrow lies on the line. Points
 * come in stage pixels; the arrow is measured in logical pixels.
 */
export class ArrowTrail {
    constructor() {
        this._path = new TrailPath();
        this._points = [];
        this._heading = null;
    }

    begin(x, y) {
        this._path.begin(x, y);
        this._points = [[x, y]];
        this._heading = null;
    }

    /**
     * `{pieces, arrow}` for this pointer position, `null` if it is too close to the last one: the new bars, and
     * `{x, y, angle, length}` of the arrow, whose tip is at `x, y`, or `null`.
     */
    add(x, y, width, arrowScale, scale) {
        const last = this._points[this._points.length - 1];
        if (Math.hypot(x - last[0], y - last[1]) < MINIMUM_DISTANCE * scale)
            return null;
        this._points.push([x, y]);
        // Older points are not looked at again.
        if (this._points.length > MAXIMUM_LOOKBACK + 1)
            this._points.shift();
        const piece = this._path.add(x, y, width);
        const logical = this._points.map(point => [point[0] / scale, point[1] / scale]);
        const head = trailArrow(logical, width / scale, arrowScale, this._heading);
        this._heading = head?.heading ?? null;
        const arrow = head === null ? null
            : {x: head.tip[0] * scale, y: head.tip[1] * scale, angle: head.angle, length: head.length * scale};
        return {pieces: piece === null ? [] : [piece], arrow};
    }
}

/** Radius of the glow around a line of `width` logical pixels, as under X11. */
export function glowRadius(width) {
    return Math.max(6, 1.5 * width);
}

/** `piece` made `extra` wider and longer around the same line, for a layer of the glow. */
export function widened(piece, extra) {
    const length = piece.length + extra;
    return {
        ...piece, x: piece.x - extra / 2, y: piece.y - extra / 2, length, height: piece.height + extra,
        pivotX: (piece.pivotX * piece.length + extra / 2) / length,
    };
}

