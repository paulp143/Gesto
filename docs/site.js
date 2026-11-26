// Animated hero background for the Gesto website (issue #134): slow blue particles and gesture strokes that
// draw themselves with an arrow head. It uses only the canvas of this page: no network access, no storage,
// no cookies. It stops when the page is hidden or the hero is off screen, and it draws one still frame
// when the visitor prefers reduced motion.
(function () {
    'use strict';

    var canvas = document.getElementById('hero-canvas');
    if (!canvas || !canvas.getContext) {
        return;
    }
    var context = canvas.getContext('2d');
    if (!context) {
        return;
    }

    var reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
    var DIRECTIONS = { L: [-1, 0], R: [1, 0], U: [0, -1], D: [0, 1] };
    var KEYS = ['L', 'R', 'U', 'D'];
    var MAX_STROKES = 4;
    var SPAWN_SECONDS = 1.5;

    var width = 0;
    var height = 0;
    var ratio = 1;
    var particles = [];
    var strokes = [];
    var stillStrokes = null;
    var spawnTimer = 0;
    var lastTime = 0;
    var frame = 0;
    var heroVisible = true;
    var resizePending = false;

    function random(min, max) {
        return min + Math.random() * (max - min);
    }

    function resize() {
        resizePending = false;
        var newWidth = canvas.clientWidth;
        var newHeight = canvas.clientHeight;
        var newRatio = Math.min(window.devicePixelRatio || 1, 2);
        if (particles.length && newWidth === width && newHeight === height && newRatio === ratio) {
            return;
        }
        var widthChanged = newWidth !== width;
        width = newWidth;
        height = newHeight;
        ratio = newRatio;
        canvas.width = Math.round(width * ratio);
        canvas.height = Math.round(height * ratio);
        context.setTransform(ratio, 0, 0, ratio, 0, 0);
        // A change of the height alone (for example the toolbar of a phone browser) keeps the particles.
        if (widthChanged || !particles.length) {
            var count = Math.max(24, Math.min(80, Math.round((width * height) / 16000)));
            particles = [];
            for (var i = 0; i < count; i++) {
                particles.push({
                    x: random(0, width),
                    y: random(0, height),
                    vx: random(-6, 6),
                    vy: random(-6, 6),
                    radius: random(0.6, 2),
                    phase: random(0, Math.PI * 2)
                });
            }
            stillStrokes = null;
        }
        if (reducedMotion.matches) {
            drawStill();
        }
    }

    function newStroke() {
        var steps = 1 + Math.floor(Math.random() * 3);
        var path = [];
        var previous = null;
        var length = random(50, 110);
        var x = random(width * 0.05, width * 0.95);
        var y = random(height * 0.1, height * 0.9);
        path.push([x, y]);
        for (var i = 0; i < steps; i++) {
            var key;
            do {
                key = KEYS[Math.floor(Math.random() * KEYS.length)];
            } while (previous && (key === previous || isOpposite(key, previous)));
            x += DIRECTIONS[key][0] * length;
            y += DIRECTIONS[key][1] * length;
            path.push([x, y]);
            previous = key;
        }
        return { path: path, length: length, steps: steps, age: 0, duration: 1.1 * steps + 1.6 };
    }

    function isOpposite(a, b) {
        return DIRECTIONS[a][0] === -DIRECTIONS[b][0] && DIRECTIONS[a][1] === -DIRECTIONS[b][1];
    }

    function drawParticles(time) {
        for (var i = 0; i < particles.length; i++) {
            var particle = particles[i];
            var alpha = 0.25 + 0.25 * Math.sin(time * 0.8 + particle.phase);
            context.beginPath();
            context.fillStyle = 'rgba(120, 170, 255, ' + alpha.toFixed(3) + ')';
            context.arc(particle.x, particle.y, particle.radius, 0, Math.PI * 2);
            context.fill();
        }
    }

    // Draws the stroke up to `progress` (0..1 of its length) and an arrow head at the tip.
    function drawStroke(stroke, progress, alpha) {
        var segments = stroke.path.length - 1;
        var reach = progress * segments;
        context.lineCap = 'round';
        context.lineJoin = 'round';
        context.beginPath();
        context.moveTo(stroke.path[0][0], stroke.path[0][1]);
        var tipX = stroke.path[0][0];
        var tipY = stroke.path[0][1];
        var dx = 0;
        var dy = 0;
        for (var i = 0; i < segments && reach > 0; i++) {
            var part = Math.min(1, reach);
            var from = stroke.path[i];
            var to = stroke.path[i + 1];
            tipX = from[0] + (to[0] - from[0]) * part;
            tipY = from[1] + (to[1] - from[1]) * part;
            dx = Math.sign(to[0] - from[0]);
            dy = Math.sign(to[1] - from[1]);
            context.lineTo(tipX, tipY);
            reach -= 1;
        }
        // The glow is a wider, fainter stroke under the line. Canvas shadow blur would be redrawn on every
        // frame of the hero animation and is the most expensive 2D operation.
        context.lineWidth = 9;
        context.strokeStyle = 'rgba(70, 130, 255, ' + (alpha * 0.18).toFixed(3) + ')';
        context.stroke();
        context.lineWidth = 3;
        context.strokeStyle = 'rgba(95, 150, 255, ' + alpha.toFixed(3) + ')';
        context.stroke();
        if (progress > 0 && (dx !== 0 || dy !== 0)) {
            context.beginPath();
            context.fillStyle = 'rgba(95, 150, 255, ' + alpha.toFixed(3) + ')';
            context.moveTo(tipX + dx * 12, tipY + dy * 12);
            context.lineTo(tipX + dy * 8, tipY + dx * 8);
            context.lineTo(tipX - dy * 8, tipY - dx * 8);
            context.closePath();
            context.fill();
        }
    }

    // The still frame for reduced motion: drawn from strokes that are made once per size, so it does not
    // change while the visitor scrolls.
    function drawStill() {
        context.clearRect(0, 0, width, height);
        drawParticles(0);
        if (!stillStrokes) {
            stillStrokes = [newStroke(), newStroke(), newStroke()];
        }
        for (var i = 0; i < stillStrokes.length; i++) {
            drawStroke(stillStrokes[i], 1, 0.35);
        }
    }

    function step(now) {
        frame = 0;
        var time = now / 1000;
        var delta = Math.min(0.05, lastTime ? time - lastTime : 0.016);
        lastTime = time;

        spawnTimer -= delta;
        if (spawnTimer <= 0 && strokes.length < MAX_STROKES) {
            strokes.push(newStroke());
            spawnTimer = SPAWN_SECONDS;
        }

        context.clearRect(0, 0, width, height);
        for (var i = 0; i < particles.length; i++) {
            var particle = particles[i];
            particle.x += particle.vx * delta;
            particle.y += particle.vy * delta;
            if (particle.x < -5) { particle.x = width + 5; }
            if (particle.x > width + 5) { particle.x = -5; }
            if (particle.y < -5) { particle.y = height + 5; }
            if (particle.y > height + 5) { particle.y = -5; }
        }
        drawParticles(time);

        for (var j = strokes.length - 1; j >= 0; j--) {
            var stroke = strokes[j];
            stroke.age += delta;
            var drawing = stroke.steps * 1.1;
            var progress = Math.min(1, stroke.age / drawing);
            var fade = stroke.age > drawing + 0.6 ? Math.max(0, 1 - (stroke.age - drawing - 0.6) / (stroke.duration - drawing - 0.6)) : 1;
            if (stroke.age >= stroke.duration) {
                strokes.splice(j, 1);
                continue;
            }
            drawStroke(stroke, progress, 0.55 * fade);
        }
        schedule();
    }

    function shouldRun() {
        return !document.hidden && heroVisible && !reducedMotion.matches;
    }

    function schedule() {
        if (!frame && shouldRun()) {
            frame = window.requestAnimationFrame(step);
        }
    }

    function stop() {
        if (frame) {
            window.cancelAnimationFrame(frame);
            frame = 0;
        }
        lastTime = 0;
    }

    function update() {
        if (reducedMotion.matches) {
            stop();
            drawStill();
        } else if (shouldRun()) {
            schedule();
        } else {
            stop();
        }
    }

    window.addEventListener('resize', function () {
        if (!resizePending) {
            resizePending = true;
            window.requestAnimationFrame(resize);
        }
    });
    document.addEventListener('visibilitychange', update);
    if (reducedMotion.addEventListener) {
        reducedMotion.addEventListener('change', update);
    }
    if (window.IntersectionObserver) {
        new IntersectionObserver(function (entries) {
            heroVisible = entries[entries.length - 1].isIntersecting;
            update();
        }).observe(canvas);
    }

    resize();
    update();
})();

// Try-out for the gestures section (issue #134): draw a gesture in the box and see the directions that
// Gesto recognizes and the action bound to them. Everything stays in the page: nothing is sent or stored.
(function () {
    'use strict';

    var canvas = document.getElementById('try-canvas');
    var hint = document.getElementById('try-hint');
    var result = document.getElementById('try-result');
    var status = document.getElementById('try-status');
    if (!canvas || !canvas.getContext || !result) {
        return;
    }
    var context = canvas.getContext('2d');
    if (!context) {
        return;
    }
    var keysElement = result.querySelector('.try-keys');
    var actionElement = result.querySelector('.try-action');
    var cards = document.querySelectorAll('[data-gesture]');

    // recognizer:start
    // Port of GestoCore/Sources/GestoCore/GestureRecognizer.swift with its default configuration
    // (RecognizerConfiguration.swift): 20 points minimum segment, 10 degrees ambiguity band, 8 directions.
    var MIN_SEGMENT = 20;
    var AMBIGUITY_RATIO = Math.tan((45 - 10) * Math.PI / 180);
    var MAX_DIRECTIONS = 8;
    var ARROWS = { L: '←', R: '→', U: '↑', D: '↓' };
    // Eight of the default global gestures (ActionMap.globalDefaults has more). The texts equal the cards
    // in the gestures section of the page; a test compares them.
    var GESTURES = {
        L: 'Back',
        R: 'Forward',
        UL: 'Undo',
        UR: 'Redo',
        DR: 'Close window',
        UD: 'Open Gesto settings',
        D: 'Open the app menu',
        UDUL: 'Quit the app (confirm with ↑ ↓ ↑ →)'
    };

    // Screen convention: y grows downward, so up means a decreasing y.
    function classify(dx, dy, previous) {
        var absX = Math.abs(dx);
        var absY = Math.abs(dy);
        var horizontal = dx >= 0 ? 'R' : 'L';
        var vertical = dy >= 0 ? 'D' : 'U';
        if (absY <= absX * AMBIGUITY_RATIO) { return horizontal; }
        if (absX <= absY * AMBIGUITY_RATIO) { return vertical; }
        if (previous === horizontal || previous === vertical) { return previous; }
        return absX >= absY ? horizontal : vertical;
    }

    function createRecognizer() {
        var anchor = null;
        var directions = [];
        var overflowed = false;
        return {
            append: function (x, y) {
                if (overflowed || !isFinite(x) || !isFinite(y)) { return; }
                if (!anchor) {
                    anchor = { x: x, y: y };
                    return;
                }
                var dx = x - anchor.x;
                var dy = y - anchor.y;
                if (dx * dx + dy * dy < MIN_SEGMENT * MIN_SEGMENT) { return; }
                var last = directions.length ? directions[directions.length - 1] : null;
                var direction = classify(dx, dy, last);
                if (last !== direction) {
                    if (directions.length >= MAX_DIRECTIONS) {
                        overflowed = true;
                        directions = [];
                        return;
                    }
                    directions.push(direction);
                }
                anchor = { x: x, y: y };
            },
            directions: function () { return overflowed ? '' : directions.join(''); },
            isOverflowed: function () { return overflowed; },
            reset: function () {
                anchor = null;
                directions = [];
                overflowed = false;
            },
            finish: function () {
                var gesture = overflowed ? '' : directions.join('');
                this.reset();
                return gesture;
            }
        };
    }
    // recognizer:end

    var MAX_POINTS = 3000;
    var FADE_SECONDS = 0.7;
    var HIGHLIGHT_MILLISECONDS = 1600;
    var recognizer = createRecognizer();
    var points = [];
    var bounds = { left: 0, top: 0 };
    var drawing = false;
    var activePointer = null;
    var fadeStart = null;
    var fadeFrame = 0;
    var renderFrame = 0;
    var resizePending = false;
    var matchTimer = 0;
    var width = 0;
    var height = 0;

    function resize() {
        resizePending = false;
        var newWidth = canvas.clientWidth;
        var newHeight = canvas.clientHeight;
        if (canvas.width && newWidth === width && newHeight === height) {
            return;
        }
        var ratio = Math.min(window.devicePixelRatio || 1, 2);
        width = newWidth;
        height = newHeight;
        canvas.width = Math.round(width * ratio);
        canvas.height = Math.round(height * ratio);
        context.setTransform(ratio, 0, 0, ratio, 0, 0);
        render(1);
    }

    function render(alpha) {
        context.clearRect(0, 0, width, height);
        if (points.length < 1 || alpha <= 0) { return; }
        context.lineWidth = 5;
        context.lineCap = 'round';
        context.lineJoin = 'round';
        context.strokeStyle = 'rgba(95, 150, 255, ' + alpha.toFixed(3) + ')';
        context.shadowColor = 'rgba(70, 130, 255, ' + alpha.toFixed(3) + ')';
        context.shadowBlur = 16;
        context.beginPath();
        context.moveTo(points[0][0], points[0][1]);
        for (var i = 1; i < points.length; i++) {
            context.lineTo(points[i][0], points[i][1]);
        }
        if (points.length === 1) {
            context.lineTo(points[0][0] + 0.1, points[0][1]);
        }
        context.stroke();
        context.shadowBlur = 0;
    }

    // At most one redraw per frame, however many pointer events arrive.
    function requestRender() {
        if (!renderFrame) {
            renderFrame = window.requestAnimationFrame(function () {
                renderFrame = 0;
                if (drawing) { render(1); }
            });
        }
    }

    function showHint() {
        if (hint) { hint.classList.remove('is-hidden'); }
    }

    function stopFrames() {
        if (fadeFrame) {
            window.cancelAnimationFrame(fadeFrame);
            fadeFrame = 0;
        }
        if (renderFrame) {
            window.cancelAnimationFrame(renderFrame);
            renderFrame = 0;
        }
    }

    function fade(now) {
        if (fadeStart === null) { fadeStart = now / 1000; }
        var progress = (now / 1000 - fadeStart) / FADE_SECONDS;
        if (progress >= 1) {
            fadeFrame = 0;
            points = [];
            render(0);
            showHint();
            return;
        }
        render(Math.min(1, Math.max(0, 1 - progress)));
        fadeFrame = window.requestAnimationFrame(fade);
    }

    function startFade() {
        stopFrames();
        if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
            points = [];
            render(0);
            showHint();
            return;
        }
        fadeStart = null;
        fadeFrame = window.requestAnimationFrame(fade);
    }

    function spell(sequence) {
        var symbols = [];
        for (var i = 0; i < sequence.length; i++) {
            symbols.push(ARROWS[sequence.charAt(i)]);
        }
        return symbols.join(' ');
    }

    // Writes only what changed, so a screen reader is not told the same thing again.
    function show(keys, action) {
        if (keysElement.textContent !== keys) { keysElement.textContent = keys; }
        if (actionElement.textContent !== action) { actionElement.textContent = action; }
    }

    // The final result is announced once, in a separate live region.
    function announce(text) {
        if (status) { status.textContent = text; }
    }

    function highlight(sequence) {
        window.clearTimeout(matchTimer);
        for (var i = 0; i < cards.length; i++) {
            cards[i].classList.toggle('matched', cards[i].getAttribute('data-gesture') === sequence);
        }
        if (sequence) {
            matchTimer = window.setTimeout(function () { highlight(''); }, HIGHLIGHT_MILLISECONDS);
        }
    }

    function addPoint(event) {
        var x = event.clientX - bounds.left;
        var y = event.clientY - bounds.top;
        recognizer.append(x, y);
        if (points.length < MAX_POINTS) {
            points.push([x, y]);
        }
    }

    function showLive() {
        var sequence = recognizer.directions();
        if (recognizer.isOverflowed()) {
            show('', 'Too many direction changes. Gesto ignores scribbles.');
        } else if (sequence) {
            show(spell(sequence), GESTURES[sequence] || '');
        }
    }

    function showFinal(sequence, overflowed) {
        var keys = '';
        var action;
        if (overflowed) {
            action = 'Too many direction changes. Gesto ignores scribbles.';
        } else if (!sequence) {
            action = 'No gesture. A plain right-click still opens the context menu in Gesto.';
        } else if (GESTURES[sequence]) {
            keys = spell(sequence);
            action = GESTURES[sequence];
            highlight(sequence);
        } else {
            keys = spell(sequence);
            action = 'Not one of the eight gestures above. Gesto may bind it to another action.';
        }
        show(keys, action);
        announce(keys ? keys + ': ' + action : action);
    }

    function release(pointerId) {
        try {
            if (canvas.hasPointerCapture(pointerId)) {
                canvas.releasePointerCapture(pointerId);
            }
        } catch (error) {
            // Nothing to release.
        }
    }

    // Ends the stroke without a result: the pointer was lost, the window lost focus or the tab was hidden.
    function cancelStroke() {
        if (!drawing) { return; }
        drawing = false;
        release(activePointer);
        activePointer = null;
        recognizer.reset();
        show('', '');
        startFade();
    }

    function end(event) {
        if (!drawing || event.pointerId !== activePointer) { return; }
        drawing = false;
        activePointer = null;
        release(event.pointerId);
        var overflowed = recognizer.isOverflowed();
        showFinal(recognizer.finish(), overflowed);
        startFade();
    }

    canvas.addEventListener('pointerdown', function (event) {
        if (drawing) { return; }
        if (event.pointerType === 'mouse' && event.button !== 0 && event.button !== 2) { return; }
        event.preventDefault();
        try {
            canvas.setPointerCapture(event.pointerId);
        } catch (error) {
            // The pointer is already gone: draw without capture.
        }
        var rect = canvas.getBoundingClientRect();
        bounds = { left: rect.left, top: rect.top };
        drawing = true;
        activePointer = event.pointerId;
        stopFrames();
        points = [];
        recognizer.reset();
        highlight('');
        announce('');
        if (hint) { hint.classList.add('is-hidden'); }
        show('', '');
        addPoint(event);
        render(1);
    });
    canvas.addEventListener('pointermove', function (event) {
        if (!drawing || event.pointerId !== activePointer) { return; }
        addPoint(event);
        showLive();
        requestRender();
    });
    canvas.addEventListener('pointerup', end);
    canvas.addEventListener('pointercancel', function (event) {
        if (drawing && event.pointerId === activePointer) { cancelStroke(); }
    });
    canvas.addEventListener('lostpointercapture', function (event) {
        if (drawing && event.pointerId === activePointer) { cancelStroke(); }
    });
    window.addEventListener('blur', cancelStroke);
    document.addEventListener('visibilitychange', function () {
        if (document.hidden) { cancelStroke(); }
    });
    // The right button is the gesture button: keep the browser's context menu out of the way here.
    canvas.addEventListener('contextmenu', function (event) { event.preventDefault(); });
    window.addEventListener('resize', function () {
        if (!resizePending) {
            resizePending = true;
            window.requestAnimationFrame(resize);
        }
    });

    resize();
    if (hint) { hint.classList.add('is-ready'); }
})();
