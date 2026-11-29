#!/bin/bash
# Smoke test of the Linux daemon (issue #172): starts `gesto --no-agent` without input rights, checks that
# it reports the missing permission, reacts to the settings file, refuses a second instance and ends
# cleanly on SIGTERM. No devices are needed, so it runs in Docker and CI.
# Usage: smoke-daemon.sh <path-to-gesto>
set -euo pipefail

gesto="${1:?usage: $0 <path-to-gesto>}"
work=$(mktemp -d)
log="$work/gesto.log"
pid=""
cleanup() {
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then kill -KILL "$pid" 2>/dev/null || true; fi
    rm -rf "$work"
}
trap cleanup EXIT

fail() {
    echo "FAIL: $1" >&2
    echo "--- daemon log ---" >&2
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

export XDG_CONFIG_HOME="$work/config"
export XDG_RUNTIME_DIR="$work/run"
mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
unset DISPLAY WAYLAND_DISPLAY XDG_SESSION_TYPE

"$gesto" --no-agent 2>"$log" &
pid=$!
wait_for_log "status: permissionMissing"
kill -0 "$pid" 2>/dev/null || fail "the daemon exited although it should wait for rights"

# A change of settings.json (replaced by rename, like the settings window does) pauses the gestures.
[ -d "$XDG_CONFIG_HOME/gesto" ] || fail "the daemon did not create $XDG_CONFIG_HOME/gesto"
printf '{"gesturesEnabled": false}' > "$XDG_CONFIG_HOME/gesto/settings.json.tmp" || fail "cannot write the settings file"
mv "$XDG_CONFIG_HOME/gesto/settings.json.tmp" "$XDG_CONFIG_HOME/gesto/settings.json" || fail "cannot replace the settings file"
wait_for_log "status: paused"

second_status=0
"$gesto" --no-agent 2>"$work/second.log" || second_status=$?
[ "$second_status" -eq 0 ] || fail "the second instance exited with $second_status"
grep -q -F "already running" "$work/second.log" || fail "the second instance did not say it is already running"

kill -TERM "$pid"
status=0
wait "$pid" || status=$?
pid=""
[ "$status" -eq 0 ] || fail "the daemon exited with $status after SIGTERM"

# With an agent next to the daemon (a script that speaks the line protocol on its standard input, like the
# GTK agent does): the daemon must find it, start it and send it the problem and the tray state.
# The scenario above left "gesturesEnabled": false behind; a new daemon would start paused.
rm -f "$XDG_CONFIG_HOME/gesto/settings.json"
bin="$work/bin"
mkdir -p "$bin"
cp "$gesto" "$bin/gesto"
cat > "$bin/gesto-agent" <<'AGENT'
#!/bin/sh
printf 'ready\t0\n' >&0
cat > "$AGENT_RECEIVED"
AGENT
chmod +x "$bin/gesto-agent"
export AGENT_RECEIVED="$work/agent-received"
"$bin/gesto" 2>"$log" &
pid=$!
wait_for_log "status: permissionMissing"
for _ in $(seq 1 50); do
    if grep -q -F "tray	attention" "$AGENT_RECEIVED" 2>/dev/null && grep -q -F "problem	" "$AGENT_RECEIVED" 2>/dev/null; then break; fi
    sleep 0.2
done
grep -q -F "tray	attention" "$AGENT_RECEIVED" 2>/dev/null || fail "the agent never got the tray state (received: $(cat "$AGENT_RECEIVED" 2>/dev/null))"
grep -q -F "problem	" "$AGENT_RECEIVED" || fail "the agent never got the problem notification"
kill -TERM "$pid"
status=0
wait "$pid" || status=$?
pid=""
[ "$status" -eq 0 ] || fail "the daemon with an agent exited with $status after SIGTERM"
unset AGENT_RECEIVED

# Without XDG_RUNTIME_DIR the lock file lives in $HOME/.config/gesto, and neither .config nor gesto
# exists yet on a fresh account: the daemon must create both instead of giving up.
home="$work/home"
mkdir -p "$home"
env -u XDG_RUNTIME_DIR -u XDG_CONFIG_HOME HOME="$home" "$gesto" --no-agent 2>"$log" &
pid=$!
wait_for_log "status: permissionMissing"
[ -f "$home/.config/gesto/gesto.lock" ] || fail "the lock file was not created below HOME"
kill -TERM "$pid"
status=0
wait "$pid" || status=$?
pid=""
[ "$status" -eq 0 ] || fail "the daemon without XDG_RUNTIME_DIR exited with $status after SIGTERM"
echo "ok: daemon smoke test"
