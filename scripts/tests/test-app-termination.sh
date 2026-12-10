#!/bin/bash
# Quitting from the main run loop while the delegate answers .terminateLater (issue #234). Compiles the app's
# AppTermination.swift with a small AppKit harness and runs it as its own process.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

repo_root=$(cd "$scripts_dir/.." && pwd)
harness="$TEST_TMP/app-termination-harness"

assert_exit 0 swiftc -swift-version 6 -warnings-as-errors -parse-as-library -o "$harness" \
    "$repo_root/GestoMac/Sources/GestoMac/AppTermination.swift" \
    "$scripts_dir/tests/app-termination-harness.swift"

if [ -x "$harness" ]; then
    # The fix: the app quits cleanly within the 5 s watchdog.
    assert_exit 0 "$harness" fixed
    assert_output_contains "clean exit"
    # Negative control: the old direct call still deadlocks, so a passing "fixed" run means something.
    assert_exit 3 "$harness" direct
    assert_output_contains "HANG"
fi

finish
