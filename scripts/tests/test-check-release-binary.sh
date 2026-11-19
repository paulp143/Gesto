#!/bin/bash
# Tests for scripts/release/check-release-binary.sh (issue #128).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

check="$scripts_dir/release/check-release-binary.sh"

# make_app <name> <line>...: an app whose executable is a text file with one marker per line.
make_app() {
    local app="$TEST_TMP/$1.app"
    shift
    mkdir -p "$app/Contents/MacOS"
    printf '%s\n' "$@" > "$app/Contents/MacOS/Gesto"
    echo "$app"
}

# Release mode: control markers present, no Debug marker.
app=$(make_app release-ok MacGestureEventTap StatusMenuContent)
assert_exit 0 "$check" "$app"

# Release mode: a Debug marker leaked into the binary.
app=$(make_app release-leak MacGestureEventTap StatusMenuContent StrokeRecordingController)
assert_exit 1 "$check" "$app"
assert_output_contains "StrokeRecordingController"

# Release mode: a leaked Debug string literal.
app=$(make_app release-leak-string MacGestureEventTap StatusMenuContent "Mausbahnen aufzeichnen")
assert_exit 1 "$check" "$app"
assert_output_contains "Mausbahnen aufzeichnen"

# Release mode: without control markers the search proves nothing.
app=$(make_app release-empty "something else")
assert_exit 1 "$check" "$app"
assert_output_contains "control marker"

# --expect-debug: all Debug markers present.
debug_markers=(StrokeRecordingController StrokeRecordingMenuSection FixtureDirectoryWriter
    FixtureExportError SiteDetectionDiagnostics SiteDetectionMenuSection SiteReadStatistics
    MeasuringSiteSource "Mausbahnen aufzeichnen" "Hilfeleiste zeigen" "Seitenerkennung (Test #114)")
app=$(make_app debug-ok "${debug_markers[@]}")
assert_exit 0 "$check" --expect-debug "$app"

# --expect-debug: one marker missing means the marker list is out of date.
app=$(make_app debug-missing "${debug_markers[@]:0:10}")
assert_exit 1 "$check" --expect-debug "$app"
assert_output_contains "Seitenerkennung (Test #114)"

# Not an app bundle, and a missing path.
mkdir -p "$TEST_TMP/empty.app"
assert_exit 2 "$check" "$TEST_TMP/empty.app"
assert_exit 2 "$check"

finish
