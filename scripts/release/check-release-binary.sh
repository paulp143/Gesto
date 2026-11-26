#!/bin/bash
# Checks that Debug-only code is absent from a Release app (issue #128).
# Usage: check-release-binary.sh [--expect-debug] <App.app>
# Default mode: the control markers must be found and no Debug marker may be found.
# --expect-debug (for the Debug build in CI): every Debug marker must be found, so that an outdated
# marker list is noticed.
set -euo pipefail

usage() {
    echo "usage: check-release-binary.sh [--expect-debug] <App.app>" >&2
    exit 2
}

expect_debug=0
app=""
while [ $# -gt 0 ]; do
    case "$1" in
        --expect-debug) expect_debug=1; shift ;;
        -*) usage ;;
        *) [ -z "$app" ] || usage; app=$1; shift ;;
    esac
done
[ -n "$app" ] || usage
[ -d "$app/Contents/MacOS" ] || { echo "error: $app/Contents/MacOS not found" >&2; exit 2; }

# Swift stores string literals shorter than 16 UTF-8 bytes inline in code, so the markers are type
# names or literals of at least 16 bytes. Keep in sync with the #if DEBUG code (issue #128):
# FixtureDirectoryWriter.swift, StrokeRecordingController.swift, SiteDetectionDiagnostics.swift,
# StatusMenu.swift, AppDelegate.swift, GestoApp.swift, MacGestureEventTap.swift, DebugMenuBarIcon.swift.
# Do not use StrokeRecorder: it lives in GestoCore and is part of other names.
debug_markers=(StrokeRecordingController StrokeRecordingMenuSection FixtureDirectoryWriter
    FixtureExportError SiteDetectionDiagnostics SiteDetectionMenuSection SiteReadStatistics
    MeasuringSiteSource DebugMenuBarIcon "Mausbahnen aufzeichnen" "Hilfeleiste zeigen" "Seitenerkennung (Test #114)")
# Present in every build; proves the binary is searchable at all.
control_markers=(MacGestureEventTap StatusMenuContent)

# The whole directory is searched so that Gesto.debug.dylib of a Debug build is covered as well.
contains() { grep -a -r -F -q -- "$1" "$app/Contents/MacOS"; }

failed=0
if [ "$expect_debug" -eq 1 ]; then
    for marker in "${debug_markers[@]}"; do
        if ! contains "$marker"; then
            echo "error: debug marker '$marker' missing; update the marker list" >&2
            failed=1
        fi
    done
    [ "$failed" -eq 0 ] && echo "ok: all Debug markers found in $app"
else
    for marker in "${control_markers[@]}"; do
        if ! contains "$marker"; then
            echo "error: control marker '$marker' not found; the check would prove nothing" >&2
            failed=1
        fi
    done
    for marker in "${debug_markers[@]}"; do
        if contains "$marker"; then
            echo "error: debug marker '$marker' found in release build" >&2
            failed=1
        fi
    done
    [ "$failed" -eq 0 ] && echo "ok: no Debug-only code found in $app"
fi
exit "$failed"
