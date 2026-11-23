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

# The configuration of the Swift recognizer, which the port must repeat.
config_swift="$scripts_dir/../GestoCore/Sources/GestoCore/RecognizerConfiguration.swift"
fixtures_dir="$scripts_dir/../GestoCore/Tests/GestoCoreTests/Fixtures"
swift_min=$(sed -n 's/.*defaultMinimumSegmentLength: Double = \([0-9.]*\).*/\1/p' "$config_swift")
swift_tolerance=$(sed -n 's/.*defaultBoundaryTolerance: Double = \([0-9.]*\).*/\1/p' "$config_swift")
swift_max=$(sed -n 's/.*defaultMaximumDirections: Int = \([0-9]*\).*/\1/p' "$config_swift")
if [ -z "$swift_min" ] || [ -z "$swift_tolerance" ] || [ -z "$swift_max" ] || [ ! -d "$fixtures_dir" ]; then
    echo "FAIL: could not read the Swift recognizer configuration or the fixtures"
    exit 1
fi

cat >"$TEST_TMP/run.js" <<'JS'
ObjC.import('Foundation');
function run(argv) {
    var path = argv[0];
    var swiftMin = Number(argv[1]);
    var swiftTolerance = Number(argv[2]);
    var swiftMax = Number(argv[3]);
    var fixturesDir = argv[4];
    var code = ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null));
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


    // The constants repeat the Swift defaults.
    expect('minimum segment equals Swift', String(MIN_SEGMENT), String(swiftMin));
    expect('maximum directions equals Swift', String(MAX_DIRECTIONS), String(swiftMax));
    expect('ambiguity ratio equals Swift', AMBIGUITY_RATIO.toFixed(9), Math.tan((45 - swiftTolerance) * Math.PI / 180).toFixed(9));

    // The tolerance band: the ratio is tan(35 degrees) = 0.7002, so 69/100 is horizontal and 71/100 is not.
    expect('just inside the horizontal band', stroke([[0, 0], [0, 100], [100, 169]]), 'DR');
    expect('just outside the band keeps the previous vertical', stroke([[0, 0], [0, 100], [100, 171]]), 'D');
    expect('just inside the vertical band', stroke([[0, 0], [100, 0], [169, 100]]), 'RD');
    expect('just outside the band keeps the previous horizontal', stroke([[0, 0], [100, 0], [171, 100]]), 'R');
    expect('outside the band switches the direction', stroke([[0, 0], [100, 0], [150, 100]]), 'RD');
    expect('after a horizontal the diagonal keeps it', stroke([[0, 0], [100, 0], [190, 100]]), 'R');
    expect('a short hook mid-stroke is ignored', stroke([[0, 0], [100, 10], [200, 0], [300, 15]]), 'R');
    expect('equal diagonal goes horizontal, negative axes', stroke([[0, 0], [-20, -20]]), 'L');

    // Overflow behaves like the Swift recognizer: discarded until finish, and reset clears it.
    var scribble = createRecognizer();
    scribble.append(0, 0);
    var sx = 0;
    var sy = 0;
    var sdirs = ['R', 'D', 'L', 'U', 'R', 'D', 'L', 'U', 'R'];
    for (var k = 0; k < sdirs.length; k++) {
        sx += vec[sdirs[k]][0];
        sy += vec[sdirs[k]][1];
        scribble.append(sx, sy);
    }
    expect('overflow is reported', String(scribble.isOverflowed()), 'true');
    expect('overflow hides the directions', scribble.directions(), '');
    scribble.append(sx + 100, sy);
    scribble.append(sx + 200, sy + 100);
    expect('points after an overflow are ignored', scribble.directions(), '');
    expect('an overflowed stroke finishes empty', scribble.finish(), '');
    expect('finish clears the overflow', String(scribble.isOverflowed()), 'false');
    scribble.append(0, 0);
    scribble.append(0, 60);
    expect('a stroke after an overflow works', scribble.finish(), 'D');
    var again = createRecognizer();
    again.append(0, 0);
    sx = 0;
    sy = 0;
    for (k = 0; k < sdirs.length; k++) {
        sx += vec[sdirs[k]][0];
        sy += vec[sdirs[k]][1];
        again.append(sx, sy);
    }
    again.reset();
    expect('reset clears the overflow', String(again.isOverflowed()), 'false');
    again.append(0, 0);
    again.append(60, 0);
    expect('reset leaves a working recognizer', again.finish(), 'R');

    // The recorded strokes of the Swift tests give the same directions.
    var letters = { up: 'U', down: 'D', left: 'L', right: 'R' };
    var files = ObjC.deepUnwrap($.NSFileManager.defaultManager.contentsOfDirectoryAtPathError($(fixturesDir), null));
    var fixtureCount = 0;
    for (var f = 0; f < files.length; f++) {
        if (files[f].slice(-5) !== '.json') { continue; }
        var text = ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(fixturesDir + '/' + files[f], $.NSUTF8StringEncoding, null));
        var fixture = JSON.parse(text);
        var expected = fixture.expected.map(function (name) { return letters[name]; }).join('');
        var recorded = fixture.points.map(function (point) { return [point.x, point.y]; });
        expect('fixture ' + files[f], stroke(recorded), expected);
        fixtureCount++;
    }
    expect('the fixtures were found', String(fixtureCount >= 10), 'true');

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
    Object.keys(GESTURES).sort().forEach(function (key) { out.push('action: ' + key + '=' + GESTURES[key]); });
    expect('Back', GESTURES.L, 'Back');
    expect('Undo', GESTURES.UL, 'Undo');
    out.push('done');
    return out.join('\n');
}
JS

assert_exit 0 osascript -l JavaScript "$TEST_TMP/run.js" "$TEST_TMP/recognizer.js" "$swift_min" "$swift_tolerance" "$swift_max" "$fixtures_dir"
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

# Each card shows the keys, the action text and an arrow that ends in the direction of its gesture,
# in agreement with the script.
grep '^action: ' "$TEST_TMP/jxa-out.txt" >"$TEST_TMP/actions.txt"
cards_report=$(python3 -I - "$index" "$TEST_TMP/actions.txt" <<'PY'
import re, sys
from html.parser import HTMLParser

arrows = {"L": "\u2190", "R": "\u2192", "U": "\u2191", "D": "\u2193"}
vectors = {"L": (-1, 0), "R": (1, 0), "U": (0, -1), "D": (0, 1)}
actions = {}
for line in open(sys.argv[2], encoding="utf-8"):
    key, _, text = line[len("action: "):].rstrip("\n").partition("=")
    actions[key] = text


class Cards(HTMLParser):
    def __init__(self):
        super().__init__()
        self.cards, self.current, self.field = [], None, None

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == "li" and "data-gesture" in a:
            self.current = {"key": a["data-gesture"], "keys": "", "action": "", "path": None, "head": None}
            self.cards.append(self.current)
        if self.current is None:
            return
        if tag == "path" and "stroke" in a.get("class", ""):
            self.current["path"] = a.get("d")
        if tag == "polygon":
            self.current["head"] = a.get("points")
        if tag == "p":
            cls = a.get("class", "")
            self.field = "keys" if "gesture-keys" in cls else "action" if "gesture-action" in cls else None

    def handle_endtag(self, tag):
        if tag == "p":
            self.field = None
        if tag == "li":
            self.current = None

    def handle_data(self, data):
        if self.current is not None and self.field:
            self.current[self.field] += data


parser = Cards()
parser.feed(open(sys.argv[1], encoding="utf-8").read())
errors = []
if sorted(c["key"] for c in parser.cards) != sorted(actions):
    errors.append("the cards and the script have different gestures")
for card in parser.cards:
    key = card["key"]
    if card["keys"].strip() != " ".join(arrows[c] for c in key):
        errors.append("card %s shows the keys '%s'" % (key, card["keys"].strip()))
    if card["action"].strip() != actions.get(key):
        errors.append("card %s says '%s', the script says '%s'" % (key, card["action"].strip(), actions.get(key)))
    if not card["path"] or not card["head"]:
        errors.append("card %s has no arrow drawing" % key)
        continue
    points = [tuple(float(v) for v in pair.split(",")) for pair in re.findall(r"[-\d.]+,[-\d.]+", card["path"])]
    (x1, y1), (x2, y2) = points[-2], points[-1]
    vx, vy = x2 - x1, y2 - y1
    dx, dy = vectors[key[-1]]
    if not (vx * dx + vy * dy > 0 and abs(vx * dy) + abs(vy * dx) < 1e-6):
        errors.append("the arrow of card %s does not end in direction %s" % (key, key[-1]))
    head = [tuple(float(v) for v in pair.split(",")) for pair in card["head"].split()]
    tip = head[0]
    if not ((tip[0] - x2) * dx + (tip[1] - y2) * dy > 0):
        errors.append("the arrow head of card %s does not point in direction %s" % (key, key[-1]))
print("\n".join(errors))
PY
)
if [ -n "$cards_report" ]; then
    echo "FAIL: gesture cards and script disagree:"
    printf '%s\n' "$cards_report" | sed 's/^/    /'
    failures=$((failures + 1))
fi

finish
