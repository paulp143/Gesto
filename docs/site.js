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
        ratio = Math.min(window.devicePixelRatio || 1, 2);
        width = canvas.clientWidth;
        height = canvas.clientHeight;
        canvas.width = Math.round(width * ratio);
        canvas.height = Math.round(height * ratio);
        context.setTransform(ratio, 0, 0, ratio, 0, 0);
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
        context.lineWidth = 3;
        context.lineCap = 'round';
        context.lineJoin = 'round';
        context.strokeStyle = 'rgba(95, 150, 255, ' + alpha.toFixed(3) + ')';
        context.shadowColor = 'rgba(70, 130, 255, ' + (alpha * 0.9).toFixed(3) + ')';
        context.shadowBlur = 12;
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
        context.shadowBlur = 0;
    }

    function drawStill() {
        context.clearRect(0, 0, width, height);
        drawParticles(0);
        for (var i = 0; i < 3; i++) {
            drawStroke(newStroke(), 1, 0.35);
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
            heroVisible = entries[0].isIntersecting;
            update();
        }).observe(canvas);
    }

    resize();
    update();
})();
