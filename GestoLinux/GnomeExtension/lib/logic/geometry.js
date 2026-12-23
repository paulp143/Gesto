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

/** As `TrailArrowHead` of GestoCore: the chord that gives the direction, and how far back it is searched. */
const MINIMUM_CHORD = 16;
const MAXIMUM_LOOKBACK = 64;
/** Points closer than this are not stored (`StrokeTrail.defaultMinimumDistance`). */
const MINIMUM_DISTANCE = 3;
const HALF_WIDTH_RATIO = 0.65;

/**
 * The arrow head at the tip of `points` (`[[x, y], …]`), the same as `TrailArrowHead` of GestoCore; `null` for a line
 * too short to have a direction.
 */
export function arrowHead(points, lineWidth, scale) {
    if (points.length < 2)
        return null;
    const length = Math.max(12, 3.5 * lineWidth) * scale;
    const chord = Math.max(MINIMUM_CHORD, length + lineWidth / 2);
    const lookback = Math.min(MAXIMUM_LOOKBACK, Math.max(1, Math.ceil(1.5 * chord / MINIMUM_DISTANCE)));
    const last = points.length - 1;
    const tip = points[last];
    let anchor = -1;
    for (let index = last - 1; index >= Math.max(0, last - lookback); index -= 1) {
        if ((tip[0] - points[index][0]) ** 2 + (tip[1] - points[index][1]) ** 2 >= chord * chord) {
            anchor = index;
            break;
        }
    }
    if (anchor < 0)
        return null;
    const [dx, dy] = [tip[0] - points[anchor][0], tip[1] - points[anchor][1]];
    const distance = Math.hypot(dx, dy);
    const [ux, uy] = [dx / distance, dy / distance];
    const half = length * HALF_WIDTH_RATIO;
    const [baseX, baseY] = [tip[0] - ux * length, tip[1] - uy * length];
    return {
        lineEndIndex: anchor,
        lineEnd: [baseX - ux * lineWidth / 2, baseY - uy * lineWidth / 2],
        tip: [tip[0], tip[1]],
        baseLeft: [baseX - uy * half, baseY + ux * half],
        baseRight: [baseX + uy * half, baseY - ux * half],
        angle: Math.atan2(uy, ux) * 180 / Math.PI,
        length,
    };
}

/**
 * The line of a stroke with an arrow at its tip: the part behind the arrow is committed as bars that stay, the end
 * that moves with the pointer is drawn anew (the tail). A reversal does not take committed bars back. Points come
 * in stage pixels; the arrow is measured in logical pixels.
 */
export class ArrowTrail {
    constructor() {
        this._path = new TrailPath();
        this._points = [];
        this._committed = 0;
    }

    begin(x, y) {
        this._path.begin(x, y);
        this._points = [[x, y]];
        this._committed = 0;
    }

    /**
     * `{pieces, tail, arrow}` for this pointer position, `null` if it is too close to the last one: the new bars
     * that stay, the bars that replace the last tail, and `{x, y, angle, length}` of the arrow or `null`.
     */
    add(x, y, width, arrowScale, scale) {
        const last = this._points[this._points.length - 1];
        if (Math.hypot(x - last[0], y - last[1]) < MINIMUM_DISTANCE * scale)
            return null;
        this._points.push([x, y]);
        const logical = this._points.map(point => [point[0] / scale, point[1] / scale]);
        const head = arrowHead(logical, width / scale, arrowScale);
        const pieces = [];
        const commit = index => {
            for (; this._committed < index; this._committed += 1) {
                const piece = this._path.add(...this._points[this._committed + 1], width);
                if (piece !== null)
                    pieces.push(piece);
            }
        };
        if (head !== null)
            commit(head.lineEndIndex);
        else
            commit(this._points.length - 1 - MAXIMUM_LOOKBACK);
        const end = head === null ? null : [head.lineEnd[0] * scale, head.lineEnd[1] * scale];
        const tailPoints = head === null ? this._points.slice(this._committed)
            : [this._points[this._committed], end];
        const tail = [];
        for (let index = 1; index < tailPoints.length; index += 1)
            tail.push(bar(tailPoints[index - 1], tailPoints[index], width));
        this._trim();
        const arrow = head === null ? null
            : {x, y, angle: head.angle, length: head.length * scale};
        return {pieces, tail, arrow};
    }

    /** Points behind the committed one are not looked at again. */
    _trim() {
        const drop = Math.min(this._committed, this._points.length - 1 - MAXIMUM_LOOKBACK);
        if (drop > 0) {
            this._points.splice(0, drop);
            this._committed -= drop;
        }
    }
}

/** A rounded bar from `from` to `to`, as `TrailPath.add` describes it, without a slot. */
function bar([fromX, fromY], [toX, toY], width) {
    const length = Math.hypot(toX - fromX, toY - fromY) + width;
    return {
        x: fromX - width / 2, y: fromY - width / 2, length, height: width,
        angle: Math.atan2(toY - fromY, toX - fromX) * 180 / Math.PI, pivotX: width / 2 / length,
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

