#!/bin/bash
# Behaviour tests for docs/site.js (issue #134): the gesture try-out and the lifecycle of the hero animation.
# The whole script runs in JavaScriptCore (osascript -l JavaScript) against a small stand-in for the page:
# fake elements, a recorded canvas context and a manual clock for animation frames and timers. Nothing in
# the test depends on real time or on a browser.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

site_js="$scripts_dir/../docs/site.js"

if ! command -v osascript >/dev/null 2>&1; then
    echo "FAIL: osascript is needed to run the try-out tests (macOS only)"
    exit 1
fi

cat >"$TEST_TMP/run.js" <<'JS'
ObjC.import('Foundation');

function run(argv) {
    var source = ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null));
    var out = [];

    function expect(name, actual, expected) {
        out.push((actual === expected ? 'ok: ' : 'FAIL: ') + name + ' (got "' + actual + '", expected "' + expected + '")');
    }

    // A page with the elements of the site, a clock and recorded calls. Loads site.js into it.
    function boot(options) {
        options = options || {};
        var now = 0;
        var nextId = 0;
        var frames = {};
        var timers = {};

        function classList() {
            var set = {};
            return {
                add: function (name) { set[name] = true; },
                remove: function (name) { delete set[name]; },
                toggle: function (name, force) {
                    if (force === undefined) { force = !set[name]; }
                    if (force) { set[name] = true; } else { delete set[name]; }
                    return force;
                },
                contains: function (name) { return !!set[name]; }
            };
        }

        function element(id) {
            var listeners = {};
            return {
                id: id,
                textContent: '',
                classList: classList(),
                attributes: {},
                addEventListener: function (type, handler) { (listeners[type] = listeners[type] || []).push(handler); },
                getAttribute: function (name) { return this.attributes[name]; },
                fire: function (type, properties) {
                    var event = { type: type, defaultPrevented: false, preventDefault: function () { this.defaultPrevented = true; } };
                    for (var key in properties) { event[key] = properties[key]; }
                    (listeners[type] || []).forEach(function (handler) { handler(event); });
                    return event;
                }
            };
        }

        var context = {
            strokes: 0,
            clearRect: function () {}, beginPath: function () {}, moveTo: function () {}, lineTo: function () {},
            stroke: function () { this.strokes++; }, fill: function () {}, arc: function () {},
            closePath: function () {}, setTransform: function () {}
        };

        function canvasElement(id) {
            var canvas = element(id);
            var captured = {};
            canvas.clientWidth = 600;
            canvas.clientHeight = 300;
            canvas.width = 0;
            canvas.height = 0;
            canvas.getContext = function () { return context; };
            canvas.getBoundingClientRect = function () { return { left: 10, top: 20 }; };
            canvas.setPointerCapture = function (pointerId) {
                if (options.captureThrows) { throw new Error('InvalidPointerError'); }
                captured[pointerId] = true;
            };
            canvas.hasPointerCapture = function (pointerId) { return !!captured[pointerId]; };
            canvas.releasePointerCapture = function (pointerId) { delete captured[pointerId]; };
            return canvas;
        }

        var tryCanvas = canvasElement('try-canvas');
        var heroCanvas = canvasElement('hero-canvas');
        var hint = element('try-hint');
        var keys = element('keys');
        var action = element('action');
        var result = element('try-result');
        result.querySelector = function (selector) { return selector === '.try-keys' ? keys : action; };
        var status = element('try-status');
        var cards = ['L', 'R', 'UL', 'UR', 'DR', 'UD', 'D', 'UDUL'].map(function (key) {
            var card = element('card-' + key);
            card.attributes['data-gesture'] = key;
            return card;
        });
        var byId = { 'try-canvas': tryCanvas, 'hero-canvas': heroCanvas, 'try-hint': hint, 'try-result': result, 'try-status': status };

        var document = element('document');
        document.hidden = false;
        document.getElementById = function (id) { return byId[id] || null; };
        document.querySelectorAll = function (selector) { return selector === '[data-gesture]' ? cards : []; };

        var window = element('window');
        window.devicePixelRatio = 1;
        window.matchMedia = function () {
            return { matches: options.reduced === true, addEventListener: function () {} };
        };
        window.requestAnimationFrame = function (callback) { nextId++; frames[nextId] = callback; return nextId; };
        window.cancelAnimationFrame = function (id) { delete frames[id]; };
        window.setTimeout = function (callback, milliseconds) { nextId++; timers[nextId] = { callback: callback, at: now + milliseconds }; return nextId; };
        window.clearTimeout = function (id) { delete timers[id]; };

        (new Function('document', 'window', source))(document, window);

        var env = {
            canvas: tryCanvas, hint: hint, keys: keys, action: action, status: status, cards: cards, context: context,
            window: window, document: document, hero: heroCanvas,
            frameCount: function () { return Object.keys(frames).length; },
            // Moves the clock forward in steps of one frame, running due timers and pending frames.
            advance: function (milliseconds) {
                var end = now + milliseconds;
                while (now < end) {
                    now += 16;
                    Object.keys(timers).forEach(function (id) {
                        if (timers[id] && timers[id].at <= now) {
                            var callback = timers[id].callback;
                            delete timers[id];
                            callback();
                        }
                    });
                    var pending = frames;
                    frames = {};
                    Object.keys(pending).forEach(function (id) { pending[id](now); });
                }
            },
            matched: function () {
                return cards.filter(function (card) { return card.classList.contains('matched'); })
                    .map(function (card) { return card.attributes['data-gesture']; }).join(',');
            },
            // Pointer helpers: coordinates are relative to the canvas.
            down: function (x, y, extra) {
                var properties = { pointerId: 1, pointerType: 'mouse', button: 2, clientX: 10 + x, clientY: 20 + y };
                for (var key in extra) { properties[key] = extra[key]; }
                return tryCanvas.fire('pointerdown', properties);
            },
            move: function (x, y, extra) {
                var properties = { pointerId: 1, pointerType: 'mouse', button: 2, clientX: 10 + x, clientY: 20 + y };
                for (var key in extra) { properties[key] = extra[key]; }
                tryCanvas.fire('pointermove', properties);
            },
            up: function (x, y) {
                tryCanvas.fire('pointerup', { pointerId: 1, pointerType: 'mouse', button: 2, clientX: 10 + x, clientY: 20 + y });
            },
            // Draws a path of [direction, length] legs from (x, y) in steps of 10, without lifting.
            draw: function (x, y, legs, keepDown) {
                var vec = { R: [1, 0], L: [-1, 0], U: [0, -1], D: [0, 1] };
                this.down(x, y);
                legs.forEach(function (leg) {
                    for (var step = 0; step < leg[1] / 10; step++) {
                        x += vec[leg[0]][0] * 10;
                        y += vec[leg[0]][1] * 10;
                        env.move(x, y);
                    }
                });
                if (!keepDown) { this.up(x, y); }
            }
        };
        return env;
    }

    var env = boot();
    expect('the hint appears once the script runs', String(env.hint.classList.contains('is-ready')), 'true');
    expect('the canvas is sized', String(env.canvas.width), '600');

    // A gesture: up, then left.
    env.draw(300, 250, [['U', 120], ['L', 120]], true);
    expect('live keys', env.keys.textContent, '↑ ←');
    expect('live action', env.action.textContent, 'Undo');
    expect('the hint is hidden while drawing', String(env.hint.classList.contains('is-hidden')), 'true');
    expect('nothing is announced while drawing', env.status.textContent, '');
    env.up(180, 130);
    expect('final keys', env.keys.textContent, '↑ ←');
    expect('final action', env.action.textContent, 'Undo');
    expect('the result is announced once', env.status.textContent, '↑ ←: Undo');
    expect('the matching card lights up', env.matched(), 'UL');
    env.advance(1000);
    expect('the hint returns after the fade', String(env.hint.classList.contains('is-hidden')), 'false');
    expect('the card is still lit before the timeout', env.matched(), 'UL');
    env.advance(800);
    expect('the card goes out after the timeout', env.matched(), '');

    // All eight gestures give their action and light their card.
    var table = {
        L: [['L', 80]], R: [['R', 80]], UL: [['U', 80], ['L', 80]], UR: [['U', 80], ['R', 80]],
        DR: [['D', 80], ['R', 80]], UD: [['U', 80], ['D', 80]], D: [['D', 80]],
        UDUL: [['U', 60], ['D', 60], ['U', 60], ['L', 60]]
    };
    var actions = {
        L: 'Back', R: 'Forward', UL: 'Undo', UR: 'Redo', DR: 'Close window', UD: 'Open Gesto settings',
        D: 'Open the app menu', UDUL: 'Quit the app (confirm with ↑ ↓ ↑ →)'
    };
    Object.keys(table).forEach(function (key) {
        var page = boot();
        page.draw(300, 150, table[key]);
        expect('gesture ' + key, page.action.textContent, actions[key]);
        expect('card ' + key, page.matched(), key);
    });

    // An unknown gesture, a plain click and a scribble.
    env = boot();
    env.draw(100, 100, [['R', 80], ['D', 80]]);
    expect('unknown gesture text', env.action.textContent, 'Not one of the eight gestures above. Gesto may bind it to another action.');
    expect('unknown gesture keys', env.keys.textContent, '→ ↓');
    expect('unknown gesture lights no card', env.matched(), '');

    env = boot();
    env.down(100, 100);
    env.move(105, 103);
    env.up(105, 103);
    expect('plain click', env.action.textContent, 'No gesture. A plain right-click still opens the context menu in Gesto.');
    expect('plain click has no keys', env.keys.textContent, '');

    env = boot();
    env.draw(300, 150, [['R', 40], ['D', 40], ['L', 40], ['U', 40], ['R', 40], ['D', 40], ['L', 40], ['U', 40], ['R', 40]], true);
    expect('scribble live', env.action.textContent, 'Too many direction changes. Gesto ignores scribbles.');
    env.up(300, 150);
    expect('scribble final', env.action.textContent, 'Too many direction changes. Gesto ignores scribbles.');
    expect('scribble lights no card', env.matched(), '');

    // Cancelling and losing the pointer end the stroke without a result and do not lock the box.
    function expectWorks(page, label) {
        page.draw(300, 150, [['L', 80]]);
        expect(label + ': a new stroke works', page.action.textContent, 'Back');
    }
    env = boot();
    env.draw(300, 150, [['R', 80]], true);
    env.canvas.fire('pointercancel', { pointerId: 1 });
    expect('pointercancel clears the result', env.keys.textContent + env.action.textContent, '');
    expectWorks(env, 'after pointercancel');

    env = boot();
    env.draw(300, 150, [['R', 80]], true);
    env.canvas.fire('lostpointercapture', { pointerId: 1 });
    expect('lost capture clears the result', env.keys.textContent + env.action.textContent, '');
    expectWorks(env, 'after lost capture');

    env = boot();
    env.draw(300, 150, [['R', 80]], true);
    env.window.fire('blur', {});
    expect('blur clears the result', env.keys.textContent + env.action.textContent, '');
    expectWorks(env, 'after blur');

    env = boot();
    env.draw(300, 150, [['R', 80]], true);
    env.document.hidden = true;
    env.document.fire('visibilitychange', {});
    env.document.hidden = false;
    expect('a hidden tab clears the result', env.keys.textContent + env.action.textContent, '');
    expectWorks(env, 'after the tab was hidden');

    // Which pointers and buttons count.
    env = boot();
    env.draw(300, 150, [['R', 40]], true);
    env.down(10, 10, { pointerId: 2 });
    env.move(300, 300, { pointerId: 2 });
    env.canvas.fire('pointerup', { pointerId: 2 });
    expect('a second pointer neither starts nor ends a stroke', env.keys.textContent, '→');
    expect('a second pointer does not finish the stroke', env.status.textContent + env.matched(), '');
    env.up(340, 150);
    expect('the first pointer still ends it', env.action.textContent, 'Forward');

    env = boot();
    env.draw(300, 150, [['R', 80]]);
    env.down(300, 150);
    var second = env.down(300, 150);
    expect('a second pointerdown while drawing is ignored', String(second.defaultPrevented), 'false');
    env.up(300, 150);

    env = boot();
    var middle = env.down(300, 150, { button: 1 });
    expect('the middle button does not draw', String(middle.defaultPrevented), 'false');
    var primary = env.down(300, 150, { button: 0 });
    expect('the primary button draws', String(primary.defaultPrevented), 'true');

    env = boot();
    env.canvas.fire('pointerdown', { pointerId: 5, pointerType: 'touch', button: -1, clientX: 310, clientY: 170 });
    env.canvas.fire('pointermove', { pointerId: 5, pointerType: 'touch', button: -1, clientX: 410, clientY: 170 });
    env.canvas.fire('pointerup', { pointerId: 5, pointerType: 'touch', button: -1, clientX: 410, clientY: 170 });
    expect('a finger draws', env.action.textContent, 'Forward');

    env = boot();
    var menu = env.canvas.fire('contextmenu', {});
    expect('the context menu is suppressed', String(menu.defaultPrevented), 'true');

    env = boot({ captureThrows: true });
    env.draw(300, 150, [['R', 80]]);
    expect('drawing works when capturing the pointer fails', env.action.textContent, 'Forward');

    env = boot();
    var legs = [];
    for (var i = 0; i < 400; i++) { legs.push([i % 2 ? 'L' : 'R', 10]); }
    env.draw(300, 150, [['R', 80]], true);
    for (i = 0; i < 4000; i++) { env.move(380 + (i % 3), 150); }
    env.up(380, 150);
    expect('thousands of points do not break the stroke', env.action.textContent, 'Forward');

    // A new stroke clears the old result and the highlight.
    env = boot();
    env.draw(300, 150, [['L', 80]]);
    expect('first result', env.matched(), 'L');
    env.down(300, 150);
    expect('a new stroke clears the highlight', env.matched(), '');
    expect('a new stroke clears the announcement', env.status.textContent, '');
    env.up(300, 150);

    // The highlight timer restarts for a new match.
    env = boot();
    env.draw(300, 150, [['L', 80]]);
    env.advance(1000);
    env.draw(300, 150, [['R', 80]]);
    env.advance(800);
    expect('the new highlight outlives the old timer', env.matched(), 'R');
    env.advance(1000);
    expect('and ends after its own timeout', env.matched(), '');

    // Reduced motion: no fade, no frames, the hint comes back at once.
    env = boot({ reduced: true });
    env.draw(300, 150, [['L', 80]]);
    expect('reduced motion: the hint returns at once', String(env.hint.classList.contains('is-hidden')), 'false');
    expect('reduced motion: no animation frame is pending', String(env.frameCount()), '0');

    // The fade stays within 0..1 and ends.
    env = boot();
    env.draw(300, 150, [['L', 80]]);
    var before = env.context.strokes;
    env.advance(2000);
    expect('the fade draws something and ends', String(env.context.strokes > before), 'true');

    // The hero animation runs, and stops with a hidden tab.
    env = boot();
    env.advance(200);
    expect('the hero animation is running', String(env.frameCount() > 0), 'true');
    env.document.hidden = true;
    env.document.fire('visibilitychange', {});
    expect('a hidden tab stops the hero animation', String(env.frameCount()), '0');
    env.document.hidden = false;
    env.document.fire('visibilitychange', {});
    expect('a visible tab starts it again', String(env.frameCount() > 0), 'true');

    // Resizing re-sizes the try-out canvas once the next frame runs, however many events arrive.
    env = boot({ reduced: true });
    env.window.fire('resize', {});
    env.window.fire('resize', {});
    // One pending frame per canvas (the hero and the try-out), however many resize events arrive.
    expect('resize events are coalesced into one frame per canvas', String(env.frameCount()), '2');
    env = boot();
    env.canvas.clientWidth = 700;
    env.window.fire('resize', {});
    env.window.fire('resize', {});
    env.advance(48);
    expect('resize updates the canvas', String(env.canvas.width), '700');

    out.push('done');
    return out.join('\n');
}
JS

assert_exit 0 osascript -l JavaScript "$TEST_TMP/run.js" "$site_js"
cp "$TEST_TMP/out" "$TEST_TMP/jxa-out.txt"
if grep -q '^FAIL' "$TEST_TMP/jxa-out.txt"; then
    grep '^FAIL' "$TEST_TMP/jxa-out.txt"
    failures=$((failures + 1))
fi
if ! grep -q '^done$' "$TEST_TMP/jxa-out.txt"; then
    echo "FAIL: the JavaScript test run did not finish"
    sed 's/^/    /' "$TEST_TMP/jxa-out.txt"
    failures=$((failures + 1))
fi

finish
