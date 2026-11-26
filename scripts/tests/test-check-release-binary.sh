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
    MeasuringSiteSource DebugMenuBarIcon "Mausbahnen aufzeichnen" "Hilfeleiste zeigen" "Seitenerkennung (Test #114)")
app=$(make_app debug-ok "${debug_markers[@]}")
assert_exit 0 "$check" --expect-debug "$app"

# --expect-debug: one marker missing means the marker list is out of date.
app=$(make_app debug-missing "${debug_markers[@]:0:11}")
assert_exit 1 "$check" --expect-debug "$app"
assert_output_contains "Seitenerkennung (Test #114)"

# Release mode: every single Debug marker is noticed, so that a marker dropped from the list in the
# script fails here. The list is kept in sync with the script by hand (see the script).
for marker in "${debug_markers[@]}"; do
    app=$(make_app "leak-${marker// /-}" MacGestureEventTap StatusMenuContent "$marker")
    assert_exit 1 "$check" "$app"
    assert_output_contains "$marker"
done

# --expect-debug with a Debug dylib next to the executable: the markers are found there as well.
app="$TEST_TMP/dylib.app"
mkdir -p "$app/Contents/MacOS"
printf '%s\n' "launcher only" > "$app/Contents/MacOS/Gesto"
printf '%s\n' "${debug_markers[@]}" > "$app/Contents/MacOS/Gesto.debug.dylib"
assert_exit 0 "$check" --expect-debug "$app"

# Not an app bundle, a missing path, an unknown option and two apps are usage errors.
mkdir -p "$TEST_TMP/empty.app"
assert_exit 2 "$check" "$TEST_TMP/empty.app"
assert_exit 2 "$check"
assert_exit 2 "$check" --expect-debug
assert_exit 2 "$check" --unknown "$TEST_TMP/release-ok.app"
assert_exit 2 "$check" "$TEST_TMP/release-ok.app" "$TEST_TMP/debug-ok.app"

finish
