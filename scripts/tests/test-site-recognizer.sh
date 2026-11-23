#!/bin/bash
# Tests the gesture recognizer of the website try-out (issue #134). The code between the
# "recognizer:start" and "recognizer:end" markers of docs/site.js is a port of
# GestoCore/Sources/GestoCore/GestureRecognizer.swift; it is run with JavaScriptCore (osascript -l JavaScript).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

site_js="$scripts_dir/../docs/site.js"
index="$scripts_dir/../docs/index.html"

if ! command -v osascript >/dev/null 2>&1; then
    echo "FAIL: osascript is needed to run the recognizer tests (macOS only)"
    exit 1
fi

if ! grep -q 'recognizer:start' "$site_js" || ! grep -q 'recognizer:end' "$site_js"; then
    echo "FAIL: docs/site.js has no recognizer markers"
    exit 1
fi

sed -n '/recognizer:start/,/recognizer:end/p' "$site_js" >"$TEST_TMP/recognizer.js"

cat >"$TEST_TMP/run.js" <<JS
ObjC.import('Foundation');
function run(argv) {
    var path = argv[0];
    var code = ObjC.unwrap(\$.NSString.stringWithContentsOfFileEncodingError(path, \$.NSUTF8StringEncoding, null));
    var out = [];
    var recognizerCode = code;
    eval(recognizerCode);

    function stroke(points) {
        var r = createRecognizer();
        for (var i = 0; i < points.length; i++) { r.append(points[i][0], points[i][1]); }
        return r.finish();
    }
    function expect(name, actual, expected) {
        out.push((actual === expected ? 'ok: ' : 'FAIL: ') + name + ' (got "' + actual + '", expected "' + expected + '")');
    }
    function line(from, to, steps) {
        var pts = [];
        for (var i = 0; i <= steps; i++) {
            pts.push([from[0] + (to[0] - from[0]) * i / steps, from[1] + (to[1] - from[1]) * i / steps]);
        }
        return pts;
    }

    expect('right', stroke(line([0, 0], [100, 0], 10)), 'R');
    expect('left', stroke(line([100, 0], [0, 0], 10)), 'L');
    expect('up', stroke(line([0, 100], [0, 0], 10)), 'U');
    expect('down', stroke(line([0, 0], [0, 100], 10)), 'D');
    expect('up then left', stroke(line([100, 100], [100, 0], 10).concat(line([100, 0], [0, 0], 10))), 'UL');
    expect('down then right', stroke(line([0, 0], [0, 100], 10).concat(line([0, 100], [100, 100], 10))), 'DR');
    expect('jitter below the minimum length', stroke([[0, 0], [5, 3], [8, -4], [-3, 6]]), '');
    expect('a single point', stroke([[10, 10]]), '');
    expect('no points', stroke([]), '');
    expect('trailing movement below the minimum is dropped', stroke(line([0, 0], [100, 0], 10).concat([[100, 6]])), 'R');
    expect('movement of exactly the minimum counts', stroke([[0, 0], [20, 0]]), 'R');
    expect('movement just below the minimum does not', stroke([[0, 0], [19.9, 0]]), '');
    expect('ambiguous diagonal without previous: dominant wins', stroke([[0, 0], [30, 28]]), 'R');
    expect('ambiguous diagonal, tie goes horizontal', stroke([[0, 0], [30, 30]]), 'R');
    expect('ambiguous diagonal keeps a previous vertical', stroke([[0, 0], [0, 100], [30, 128]]), 'D');
    expect('ambiguous diagonal keeps a previous horizontal', stroke([[0, 0], [100, 0], [130, 28]]), 'R');
    expect('ambiguous diagonal, previous not a candidate: larger horizontal part wins', stroke([[0, 0], [-100, 0], [-70, 28]]), 'LR');
    expect('ambiguous diagonal, previous not a candidate: larger vertical part wins', stroke([[0, 0], [-100, 0], [-72, 30]]), 'LD');
    expect('same direction is merged', stroke(line([0, 0], [200, 0], 20)), 'R');
    expect('the up-down-up-left quit gesture', stroke(
        line([0, 100], [0, 0], 5).concat(line([0, 0], [0, 100], 5), line([0, 100], [0, 0], 5), line([0, 0], [-100, 0], 5))), 'UDUL');
    expect('non-finite points are ignored', stroke([[0, 0], [NaN, 5], [Infinity, 0], [100, 0]]), 'R');

    // At most 8 directions; the 9th change discards the stroke, like GestureRecognizer.swift.
    var zigzag = [[0, 0]];
    var x = 0;
    var y = 0;
    var dirs = ['R', 'D', 'L', 'U', 'R', 'D', 'L', 'U', 'R'];
    var vec = { R: [40, 0], D: [0, 40], L: [-40, 0], U: [0, -40] };
    var eight = null;
    for (var i = 0; i < dirs.length; i++) {
        x += vec[dirs[i]][0];
        y += vec[dirs[i]][1];
        zigzag.push([x, y]);
        if (i === 7) { eight = zigzag.slice(); }
    }
    expect('eight directions are accepted', stroke(eight), 'RDLURDLU');
    expect('nine directions are discarded', stroke(zigzag), '');

    // The live view and a second stroke on the same recognizer.
    var r = createRecognizer();
    r.append(0, 0);
    r.append(50, 0);
    expect('live directions', r.directions(), 'R');
    expect('finish returns the stroke', r.finish(), 'R');
    r.append(0, 0);
    r.append(0, 50);
    expect('the recognizer is reusable after finish', r.finish(), 'D');
    r.append(0, 0);
    r.append(50, 0);
    r.reset();
    expect('reset discards the stroke', r.finish(), '');

    // The default gestures of the try-out.
    var keys = Object.keys(GESTURES).sort().join(',');
    out.push('keys: ' + keys);
    expect('Back', GESTURES.L, 'Back');
    expect('Undo', GESTURES.UL, 'Undo');
    out.push('done');
    return out.join('\n');
}
JS

assert_exit 0 osascript -l JavaScript "$TEST_TMP/run.js" "$TEST_TMP/recognizer.js"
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

# Every card on the page that carries a gesture has an action in the script, and the other way round.
page_keys=$(grep -o 'data-gesture="[A-Z]*"' "$index" | sed 's/data-gesture="//; s/"//' | sort | paste -sd, -)
script_keys=$(grep '^keys: ' "$TEST_TMP/jxa-out.txt" | sed 's/^keys: //')
if [ "$page_keys" != "$script_keys" ]; then
    echo "FAIL: gesture cards ($page_keys) and script actions ($script_keys) differ"
    failures=$((failures + 1))
fi

finish
