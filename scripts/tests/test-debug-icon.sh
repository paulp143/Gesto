#!/bin/bash
# Tests for the orange Debug app icon and its generator (issue #141).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

repo_root=$(cd "$scripts_dir/.." && pwd)
assets="$repo_root/GestoMac/Sources/GestoMac/Assets.xcassets"
source_set="$assets/AppIcon.appiconset"
debug_set="$assets/AppIcon-Debug.appiconset"
generator="$scripts_dir/assets/make-debug-icon.swift"

# The committed set has the same slot layout as the release icon.
if cmp -s "$source_set/Contents.json" "$debug_set/Contents.json"; then
    echo "ok: Contents.json is identical"
else
    echo "FAIL: $debug_set/Contents.json differs from or is missing next to AppIcon's"
    failures=$((failures + 1))
fi

# Every release PNG has a Debug counterpart of the same size with different pixels.
for png in "$source_set"/icon_*.png; do
    name=$(basename "$png")
    debug_png="$debug_set/$name"
    if [ ! -f "$debug_png" ]; then
        echo "FAIL: $debug_png is missing"
        failures=$((failures + 1))
        continue
    fi
    if [ "$(sips -g pixelWidth -g pixelHeight "$png" | tail -n 2)" != "$(sips -g pixelWidth -g pixelHeight "$debug_png" | tail -n 2)" ]; then
        echo "FAIL: $name has a different size"
        failures=$((failures + 1))
    elif cmp -s "$png" "$debug_png"; then
        echo "FAIL: $name is identical to the release icon"
        failures=$((failures + 1))
    else
        echo "ok: $name"
    fi
done

# The generator: usage error, missing source, and a real run into a temporary directory.
assert_exit 2 swift "$generator"
assert_exit 1 swift "$generator" "$TEST_TMP/no-such.appiconset" "$TEST_TMP/out-missing.appiconset"
assert_exit 0 swift "$generator" "$source_set" "$TEST_TMP/out.appiconset"
if [ "$(cd "$source_set" && find . -type f | sort)" = "$(cd "$TEST_TMP/out.appiconset" && find . -type f | sort)" ]; then
    echo "ok: generator writes the same file list"
else
    echo "FAIL: generator output has a different file list"
    failures=$((failures + 1))
fi
# The committed set is what the generator produces. Compared as decoded pixels, because the PNG
# encoder of another macOS version (for example on the CI runner) may write different bytes.
png_tool="$scripts_dir/tests/png-tool.swift"
for png in "$TEST_TMP"/out.appiconset/icon_*.png; do
    name=$(basename "$png")
    if [ "$(swift "$png_tool" digest "$png")" != "$(swift "$png_tool" digest "$debug_set/$name")" ]; then
        echo "FAIL: committed $name does not have the pixels the generator produces"
        failures=$((failures + 1))
    fi
done

# Generator behaviour on known pixels: transparent, white, grey, navy, half-transparent navy.
probe="$TEST_TMP/probe.appiconset"
mkdir -p "$probe"
cp "$source_set/Contents.json" "$probe/"
swift "$png_tool" make "$probe/icon_16.png" 0,0,0,0 255,255,255,255 128,128,128,255 20,40,120,255 20,40,120,128
assert_exit 0 swift "$generator" "$probe" "$TEST_TMP/probe-out.appiconset"
swift "$png_tool" pixels "$TEST_TMP/probe-out.appiconset/icon_16.png" > "$TEST_TMP/probe-pixels"
# expect_pixel <line> <description> <awk condition on r g b a>
expect_pixel() {
    if sed -n "${1}p" "$TEST_TMP/probe-pixels" | awk -F, "{ r=\$1; g=\$2; b=\$3; a=\$4; exit !($3) }"; then
        echo "ok: $2"
    else
        echo "FAIL: $2 (got $(sed -n "${1}p" "$TEST_TMP/probe-pixels"))"
        failures=$((failures + 1))
    fi
}
expect_pixel 1 "transparent pixel stays transparent" 'a == 0'
expect_pixel 2 "white stays white" 'r == 255 && g == 255 && b == 255 && a == 255'
expect_pixel 3 "grey stays grey" 'r == 128 && g == 128 && b == 128 && a == 255'
expect_pixel 4 "navy turns orange" 'r > g && g > b && a == 255'
expect_pixel 5 "half-transparent navy turns orange and keeps its alpha" 'r > g && g > b && a >= 127 && a <= 129'

# A file that is not an image fails the run and leaves no temporary file behind.
broken="$TEST_TMP/broken.appiconset"
mkdir -p "$broken"
cp "$source_set/Contents.json" "$broken/"
echo "not a png" > "$broken/icon_16.png"
assert_exit 1 swift "$generator" "$broken" "$TEST_TMP/broken-out.appiconset"
if find "$TEST_TMP/broken-out.appiconset" -name '*.tmp' 2>/dev/null | grep -q .; then
    echo "FAIL: generator left a temporary file behind"
    failures=$((failures + 1))
fi

# A source set without Contents.json is rejected.
mkdir -p "$TEST_TMP/no-contents.appiconset"
assert_exit 1 swift "$generator" "$TEST_TMP/no-contents.appiconset" "$TEST_TMP/no-contents-out.appiconset"

finish
