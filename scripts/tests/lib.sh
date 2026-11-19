#!/bin/bash
# Minimal assertions for the script tests (issues #128–#130). Source this file.
scripts_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# Used by the test files that source this one.
export scripts_dir
failures=0
TEST_TMP=$(mktemp -d)
trap 'rm -rf "$TEST_TMP"' EXIT

# assert_exit <expected-code> <command...>: runs the command, stores stdout+stderr in $TEST_TMP/out.
assert_exit() {
    local expected=$1; shift
    local actual=0
    "$@" >"$TEST_TMP/out" 2>&1 || actual=$?
    if [ "$actual" -ne "$expected" ]; then
        echo "FAIL: expected exit $expected, got $actual: $*"
        sed 's/^/    /' "$TEST_TMP/out"
        failures=$((failures + 1))
    else
        echo "ok: $*"
    fi
}

# assert_output_contains <text>: checks the output of the last assert_exit.
assert_output_contains() {
    if ! grep -F -q -- "$1" "$TEST_TMP/out"; then
        echo "FAIL: output does not contain '$1'"
        failures=$((failures + 1))
    fi
}

# make_fake_app <dir> <name> <bundle-id>: creates <dir>/<name>.app with a real Mach-O executable.
make_fake_app() {
    local app="$1/$2.app"
    mkdir -p "$app/Contents/MacOS"
    cp /usr/bin/true "$app/Contents/MacOS/$2"
    /usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string $2" \
        -c "Add :CFBundleIdentifier string $3" \
        -c "Add :CFBundlePackageType string APPL" "$app/Contents/Info.plist" >/dev/null
    echo "$app"
}

# finish: prints the summary and exits non-zero on failures. Call at the end of every test file.
finish() {
    if [ "$failures" -ne 0 ]; then
        echo "$failures failure(s) in $(basename "$0")"
        exit 1
    fi
    echo "all passed: $(basename "$0")"
}
