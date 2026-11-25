#!/bin/bash
# Tests for the argument handling of scripts/release/build-app.sh (issue #128). Every case fails
# before xcodebuild starts; the real build is covered by the CI job "GestoMac Release build".
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

build="$scripts_dir/release/build-app.sh"

# Missing or malformed options are usage errors.
assert_exit 2 "$build"
assert_exit 2 "$build" --version 1.2.3
assert_exit 2 "$build" --build 1
assert_exit 2 "$build" --version
assert_exit 2 "$build" --version 1.2.3 --build
assert_exit 2 "$build" --version 1.2 --build 1
assert_exit 2 "$build" --version 01.2.3 --build 1
assert_exit 2 "$build" --version 1.2.3-beta --build 1
assert_output_contains "not X.Y.Z"
assert_exit 2 "$build" --version 1.2.3 --build abc
assert_output_contains "not a number"
assert_exit 2 "$build" --version 1.2.3 --build 1 --unknown

# Invalid input must not create the output directory.
assert_exit 2 "$build" --version 1.2 --build 1 --output "$TEST_TMP/never-created"
if [ -e "$TEST_TMP/never-created" ]; then
    echo "FAIL: build-app.sh created its output directory before validating the input"
    failures=$((failures + 1))
fi

finish
