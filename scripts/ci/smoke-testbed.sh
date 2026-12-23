#!/bin/bash
# Smoke test of gesto-testbed: it refuses the runtime folder of a login session, and in a test folder it turns a
# scripted stroke into a shortcut without any input device. Runs in Docker and CI.
# Usage: smoke-testbed.sh <path-to-gesto-testbed> <path-to-the-GestoLinux-Resources-folder>
set -euo pipefail

testbed="${1:?usage: $0 <path-to-gesto-testbed> <resources>}"
resources="$(cd "${2:?usage: $0 <path-to-gesto-testbed> <resources>}" && pwd)"
work=$(mktemp -d)
log="$work/testbed.log"
pid=""
cleanup() {
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then kill -KILL "$pid" 2>/dev/null || true; fi
    rm -rf "$work"
}
trap cleanup EXIT

fail() {
    echo "FAIL: $1" >&2
    echo "--- testbed log ---" >&2
    cat "$log" >&2 || true
    exit 1
}

# wait_for_log <text>: up to 10 s in steps of 0.2 s.
wait_for_log() {
    for _ in $(seq 1 50); do
        if grep -q -F -- "$1" "$log" 2>/dev/null; then return 0; fi
        sleep 0.2
    done
    fail "the log never contained: $1"
}

export HOME="$work/home" XDG_CONFIG_HOME="$work/config" GESTO_DATA_DIR="$resources"
export GESTO_TESTBED_STROKES="$work/strokes"
unset DISPLAY WAYLAND_DISPLAY XDG_SESSION_TYPE
mkdir -p "$HOME"
mkfifo "$GESTO_TESTBED_STROKES"

status=0
XDG_RUNTIME_DIR=/run/user/0 timeout 10 "$testbed" 2>"$log" || status=$?
[ "$status" -eq 1 ] || fail "the testbed did not refuse /run/user (exit $status)"
grep -q -F "needs a test folder" "$log" || fail "the refusal does not say why"

export XDG_RUNTIME_DIR="$work/run"
mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
"$testbed" 2>"$log" &
pid=$!
wait_for_log "status: running"
# Left is the global "back": Alt+Left, the evdev codes 56 and 105.
echo "left" > "$GESTO_TESTBED_STROKES"
wait_for_log "testbed: stroke modifiers=56 key=105"
kill -TERM "$pid"
status=0
wait "$pid" || status=$?
pid=""
[ "$status" -eq 0 ] || fail "the testbed exited with $status after SIGTERM"
echo "ok: testbed smoke test"
