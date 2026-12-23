// Where the overlays of a stroke go, and the pieces of its line.

import {
    ArrowTrail, MAXIMUM_SEGMENTS, TrailPath, glowRadius, monitorAt, overlayOrigin, trailArrow, widened,
} from '../lib/logic/geometry.js';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import {assert, assertEqual, test} from './harness.js';

const SCREEN = {x: 0, y: 0, width: 1280, height: 720};
const HUD = {width: 100, height: 50};
const BOTTOM_CENTER = {mode: 'screen', x: 500, y: 1000};
const AT_POINTER = {mode: 'pointer', x: 0, y: 0};

// The same results as OverlayPlacement of GestoCore.
test('an overlay at a screen position keeps the margin', () => {
    assertEqual(overlayOrigin(BOTTOM_CENTER, HUD, null, SCREEN, 1), [590, 646], 'bottom center');
    assertEqual(overlayOrigin({mode: 'screen', x: 0, y: 0}, HUD, null, SCREEN, 1), [24, 24], 'top left');
    assertEqual(overlayOrigin({mode: 'screen', x: 1000, y: 0}, HUD, null, SCREEN, 1), [1156, 24], 'top right');
});

test('margin and pointer offset grow with the scale of the shell', () => {
    assertEqual(overlayOrigin(BOTTOM_CENTER, HUD, null, SCREEN, 2), [590, 622], 'bottom center');
    assertEqual(overlayOrigin(AT_POINTER, HUD, [100, 100], SCREEN, 2), [148, 148], 'at the pointer');
});

test('an overlay at the pointer stays on the monitor', () => {
    assertEqual(overlayOrigin(AT_POINTER, HUD, [100, 200], SCREEN, 1), [124, 224], 'beside the pointer');
    assertEqual(overlayOrigin(AT_POINTER, HUD, [1270, 710], SCREEN, 1), [1180, 670], 'clamped');
    assertEqual(overlayOrigin(AT_POINTER, HUD, null, SCREEN, 1), [590, 646], 'without a pointer');
});

test('the work area of a second monitor keeps its offset', () => {
    const area = {x: 1280, y: 32, width: 1000, height: 600};
    assertEqual(overlayOrigin(BOTTOM_CENTER, HUD, null, area, 1), [1730, 558], 'bottom center');
    assertEqual(overlayOrigin(BOTTOM_CENTER, {width: 2000, height: 50}, null, area, 1), [1280, 558], 'too wide');
});

test('the monitor is the one under the pointer', () => {
    const monitors = [SCREEN, {x: 1280, y: 0, width: 1920, height: 1080}];
    assertEqual(monitorAt(monitors, 10, 10), 0, 'first');
    assertEqual(monitorAt(monitors, 1280, 900), 1, 'second');
    assertEqual(monitorAt(monitors, -5, 5000), 0, 'outside');
});

test('a piece of the line runs from the last point to the new one, with round ends', () => {
    const path = new TrailPath();
    path.begin(10, 20);
    assertEqual(path.add(10, 20, 4), null, 'no movement');
    assertEqual(path.add(40, 20, 4), {slot: 0, x: 8, y: 18, length: 34, height: 4, angle: 0, pivotX: 2 / 34}, 'right');
    const down = path.add(40, 70, 4);
    assertEqual([down.slot, down.x, down.y, down.length, down.angle], [1, 38, 18, 54, 90], 'down from there');
});

test('a new stroke starts its pieces again', () => {
    const path = new TrailPath();
    path.begin(0, 0);
    path.add(10, 0, 4);
    path.begin(100, 100);
    const piece = path.add(100, 90, 4);
    assertEqual([piece.slot, piece.x, piece.y, piece.angle], [0, 98, 98, -90], 'first again');
});

test('the line never has more pieces than were measured, the oldest are used again', () => {
    const path = new TrailPath();
    path.begin(0, 0);
    const slots = new Set();
    for (let step = 1; step <= MAXIMUM_SEGMENTS + 2; step += 1)
        slots.add(path.add(step, 0, 4).slot);
    assertEqual(slots.size, MAXIMUM_SEGMENTS, 'slots');
    assert(MAXIMUM_SEGMENTS === 512, 'the number of spike S6');
    assertEqual(path.add(0, 0, 4).slot, 2, 'the third oldest next');
});

const arrowFixture = () => {
    const path = Gio.File.new_for_uri(import.meta.url).get_parent()
        .resolve_relative_path('../../Tests/Fixtures/trail-arrow.json').get_path();
    const [, bytes] = GLib.file_get_contents(path);
    return JSON.parse(new TextDecoder().decode(bytes));
};

const close = (point, expected) => Math.abs(point[0] - expected[0]) < 0.001 && Math.abs(point[1] - expected[1]) < 0.001;

test('the arrow is the same as the one of the core', () => {
    const {cases} = arrowFixture();
    assert(cases.length >= 9, 'the fixture has no cases');
    for (const {name, points, lineWidth, scale, previousHeading, arrow} of cases) {
        const actual = trailArrow(points, lineWidth, scale, previousHeading);
        if (arrow === null) {
            assert(actual === null, `${name}: no arrow`);
            continue;
        }
        assert(actual !== null, `${name}: an arrow`);
        for (const part of ['heading', 'tip', 'baseLeft', 'baseRight'])
            assert(close(actual[part], arrow[part]), `${name}: ${part}`);
    }
});

test('a short line has no arrow yet, but every point has its bar', () => {
    const trail = new ArrowTrail();
    trail.begin(0, 0);
    const step = trail.add(6, 0, 4, 1, 1);
    assertEqual(step.arrow, null, 'arrow');
    assertEqual(step.pieces.length, 1, 'one bar');
});

test('the line runs to the pointer and the arrow lies on it', () => {
    const trail = new ArrowTrail();
    trail.begin(0, 0);
    let step = null;
    for (let x = 4; x <= 80; x += 4)
        step = trail.add(x, 0, 4, 1, 1) ?? step;
    assertEqual([step.arrow.x, step.arrow.y, step.arrow.angle], [84, 0, 0], 'tip one line width ahead');
    assert(step.arrow.length === 14, 'arrow length');
    const end = step.pieces[step.pieces.length - 1];
    assert(Math.abs(end.x + end.length - end.height / 2 - 80) < 0.01, 'the last bar ends at the pointer');
});

test('the arrow keeps its direction within a stroke, not into the next one', () => {
    const trail = new ArrowTrail();
    trail.begin(0, 0);
    for (let x = 4; x <= 80; x += 4)
        trail.add(x, 0, 4, 1, 1);
    assertEqual(trail.add(76, 0, 4, 1, 1).arrow.angle, 0, 'held in the reversal');
    trail.begin(0, 0);
    assertEqual(trail.add(6, 0, 4, 1, 1).arrow, null, 'new stroke');
});

test('the arrow grows with the scale factor of the shell', () => {
    const trail = new ArrowTrail();
    trail.begin(0, 0);
    let step = null;
    for (let x = 8; x <= 160; x += 8)
        step = trail.add(x, 0, 8, 1, 2) ?? step;
    assert(step.arrow.length === 28, 'twice the logical length');
});

test('a widened bar keeps its line and its pivot', () => {
    const path = new TrailPath();
    path.begin(100, 100);
    const piece = path.add(160, 100, 4);
    const glow = widened(piece, 12);
    assertEqual([glow.height, glow.length], [16, piece.length + 12], 'size');
    assertEqual([glow.x, glow.y], [piece.x - 6, piece.y - 6], 'corner');
    assert(Math.abs(glow.x + glow.pivotX * glow.length - 100) < 1e-9, 'the pivot stays at the start');
    assertEqual(glow.angle, piece.angle, 'angle');
});

test('the glow radius grows with the line, but is never small', () => {
    assertEqual([glowRadius(2), glowRadius(4), glowRadius(12)], [6, 6, 18], 'radius');
});

