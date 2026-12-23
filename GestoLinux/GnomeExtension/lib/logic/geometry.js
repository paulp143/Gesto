// Where the overlays of a stroke go, and the pieces of its line. No GNOME imports: gjs runs the tests without a shell.
// All coordinates are stage coordinates, y down.

/** As OverlayPlacement of GestoCore, in logical pixels: both grow with the scale factor of the shell. */
export const MARGIN = 24;
export const POINTER_OFFSET = 24;
/** The line never has more points, so never more actors; spike S6 measured the frame times with this many. */
export const MAXIMUM_POINTS = 512;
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

/** As `TrailArrow` of GestoCore: the path length that gives the direction, and the straight distance it needs. */
const HEADING_ARC = 12;
const MINIMUM_FIRST_CHORD = 9;
const MINIMUM_CHORD = 5;
const MAXIMUM_LOOKBACK = 64;
/** As `StrokeTrail` of GestoCore: closer points are not stored, and what thinning starts with and leaves alone. */
const MINIMUM_DISTANCE = 3;
const INITIAL_TOLERANCE = 0.25;
const PROTECTED_NEWEST_POINTS = 8;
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
 * The points of a stroke, the same as `StrokeTrail` of GestoCore: a full trail is thinned out, the flattest points
 * first, so turns and reversals of a long stroke stay.
 */
export class StrokeTrail {
    constructor(maximumPoints = MAXIMUM_POINTS) {
        this._maximumPoints = maximumPoints;
        this.reset();
    }

    reset() {
        this.points = [];
        this._tolerance = INITIAL_TOLERANCE ** 2;
    }

    /** `true` if `[x, y]` was stored. */
    append([x, y]) {
        const last = this.points[this.points.length - 1];
        if (last !== undefined && (x - last[0]) ** 2 + (y - last[1]) ** 2 < MINIMUM_DISTANCE ** 2)
            return false;
        if (this.points.length === this._maximumPoints)
            this._thinOut();
        this.points.push([x, y]);
        return true;
    }

    /** Removes at least a quarter of the points: one pass from the start, never two neighbours. */
    _thinOut() {
        const count = this.points.length;
        const end = count - Math.max(1, Math.min(PROTECTED_NEWEST_POINTS, Math.floor(count / 4)));
        let removed = this._removable(end);
        while (removed.size < Math.floor(count / 4)) {
            this._tolerance *= 2;
            removed = this._removable(end);
        }
        this.points = this.points.filter((point, index) => !removed.has(index));
    }

    /** The indices before `end` that are flat enough to go. */
    _removable(end) {
        const removed = new Set();
        for (let index = 1; index < end; index += 1) {
            if (!removed.has(index - 1) && this._isFlat(index))
                removed.add(index);
        }
        return removed;
    }

    /** Whether the point lies within the tolerance of the segment between its neighbours. */
    _isFlat(index) {
        const [previousX, previousY] = this.points[index - 1];
        const [x, y] = this.points[index];
        const [dx, dy] = [this.points[index + 1][0] - previousX, this.points[index + 1][1] - previousY];
        const lengthSquared = dx * dx + dy * dy;
        let along = lengthSquared > 0 ? ((x - previousX) * dx + (y - previousY) * dy) / lengthSquared : 0;
        along = Math.min(1, Math.max(0, along));
        const [offX, offY] = [x - previousX - along * dx, y - previousY - along * dy];
        return !(offX * offX + offY * offY > this._tolerance);
    }
}

/**
 * The line of one stroke as a chain of rotated bars, one per point, with the arrow lying on its tip. Points come in
 * stage pixels and are kept in logical pixels, as the core keeps them.
 */
export class StrokeLine {
    constructor() {
        this._trail = new StrokeTrail();
        this._heading = null;
    }

    /** The bars of the line. */
    get count() {
        return Math.max(0, this._trail.points.length - 1);
    }

    begin(x, y, scale) {
        this._trail.reset();
        this._trail.append([x / scale, y / scale]);
        this._heading = null;
    }

    /**
     * `{bars, count, arrow}` for this pointer position, `null` if it is too close to the last one. `bars` are the
     * bars to place, each with its `slot`: the new one, or all of them after thinning; slots from `count` up are not
     * used. `arrow` is `{x, y, angle, length}` with its tip at `x, y`, or `null`; `arrowScale` is `null` without one.
     */
    add(x, y, width, arrowScale, scale) {
        const before = this._trail.points.length;
        if (before === 0 || !this._trail.append([x / scale, y / scale]))
            return null;
        const points = this._trail.points;
        const bars = [];
        for (let slot = points.length <= before ? 0 : points.length - 2; slot < points.length - 1; slot += 1)
            bars.push(bar(slot, points[slot], points[slot + 1], width, scale));
        const head = arrowScale === null ? null : trailArrow(points, width / scale, arrowScale, this._heading);
        this._heading = head?.heading ?? null;
        const arrow = head === null ? null
            : {x: head.tip[0] * scale, y: head.tip[1] * scale, angle: head.angle, length: head.length * scale};
        return {bars, count: this.count, arrow};
    }
}

/**
 * The bar from `from` to `to`: where it starts, how long and high it is, its angle in degrees around the pivot (a
 * fraction of the length, the middle of the height), and which actor shows it. Both ends reach half the line width
 * further, for round caps.
 */
function bar(slot, [fromX, fromY], [toX, toY], width, scale) {
    const [dx, dy] = [(toX - fromX) * scale, (toY - fromY) * scale];
    const length = Math.hypot(dx, dy) + width;
    return {
        slot, x: fromX * scale - width / 2, y: fromY * scale - width / 2, length, height: width,
        angle: Math.atan2(dy, dx) * 180 / Math.PI, pivotX: width / 2 / length,
    };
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

