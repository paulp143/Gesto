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
# The generator is deterministic: its output equals the committed set.
for png in "$TEST_TMP"/out.appiconset/icon_*.png; do
    name=$(basename "$png")
    if ! cmp -s "$png" "$debug_set/$name"; then
        echo "FAIL: committed $name is not what the generator produces"
        failures=$((failures + 1))
    fi
done

finish
