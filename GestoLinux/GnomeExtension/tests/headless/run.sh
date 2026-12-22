#!/bin/bash
# Tests the extension inside a real GNOME Shell 46 that draws to a virtual monitor, next to the running desktop.
# A fake daemon stands in for Gesto; Gesto itself is never started.
#
# Usage: GestoLinux/GnomeExtension/tests/headless/run.sh
# Needs gnome-shell, dbus-run-session, gsettings, gnome-extensions and gjs.
#
# The shell gets a home, runtime, config, data and cache folder of its own inside one temporary folder, a message
# bus of its own and no display of the running session, so nothing of the user's settings or apps is touched.
# Only processes started here are ended, and only the temporary folder made here is deleted.
set -euo pipefail

uuid="gesto@paulp143.github.io"
script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
extension_source="$(cd "$(dirname "$script")/../.." && pwd)"
limit_seconds=300

die() {
    echo "FAIL: $*" >&2
    exit 1
}

outer() {
    local tool root status=0
    for tool in gnome-shell dbus-run-session gsettings gnome-extensions gjs timeout mktemp; do
        command -v "$tool" >/dev/null || die "$tool is missing"
    done
    # /tmp keeps the socket paths short (108 bytes at most).
    root="$(mktemp -d /tmp/gesto-headless.XXXXXX)"
    # shellcheck disable=SC2064  # $root is expanded now, on purpose: exactly the folder made here.
    trap "rm -rf --one-file-system -- '$root'" EXIT
    mkdir "$root/home" "$root/runtime" "$root/config" "$root/data" "$root/cache" "$root/state"
    chmod 0700 "$root/runtime"

    env -u DISPLAY -u WAYLAND_DISPLAY -u DBUS_SESSION_BUS_ADDRESS -u XAUTHORITY -u SESSION_MANAGER \
        -u XDG_CURRENT_DESKTOP -u XDG_SESSION_DESKTOP -u XDG_SESSION_ID -u DESKTOP_SESSION \
        -u GNOME_SHELL_SESSION_MODE -u NOTIFY_SOCKET \
        HOME="$root/home" XDG_RUNTIME_DIR="$root/runtime" XDG_CONFIG_HOME="$root/config" \
        XDG_DATA_HOME="$root/data" XDG_CACHE_HOME="$root/cache" XDG_STATE_HOME="$root/state" \
        XDG_SESSION_TYPE=wayland GSETTINGS_BACKEND=keyfile GIO_USE_VFS=local GVFS_DISABLE_FUSE=1 \
        GESTO_HEADLESS_ROOT="$root" \
        timeout --kill-after=10 "$limit_seconds" dbus-run-session -- "$script" --inside || status=$?
    return "$status"
}

# Everything below runs on the private message bus with the isolated environment.

shell_pid=""
daemon_pid=""

stop_process() {
    local pid="$1"
    [[ -n "$pid" ]] || return 0
    kill "$pid" 2>/dev/null || return 0
    for _ in $(seq 50); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.1
    done
    kill -KILL "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
}

cleanup() {
    stop_process "$daemon_pid"
    stop_process "$shell_pid"
}

# wait_until <description> <command...>
wait_until() {
    local description="$1"
    shift
    for _ in $(seq 200); do
        if "$@" >/dev/null 2>&1; then
            return 0
        fi
        sleep 0.1
    done
    echo "--- daemon log" >&2
    cat "$daemon_log" >&2 || true
    echo "--- end of the shell log" >&2
    tail -n 60 "$shell_log" >&2 || true
    die "timed out: $description"
}

# start_daemon <log name> [fake daemon options...]
start_daemon() {
    daemon_log="$GESTO_HEADLESS_ROOT/$1.log"
    shift
    gjs -m "$(dirname "$script")/fake-daemon.js" "$XDG_RUNTIME_DIR/gesto-shell.sock" "$@" >"$daemon_log" &
    daemon_pid=$!
}

stop_daemon() {
    stop_process "$daemon_pid"
    daemon_pid=""
}

# hello_count <role> <number>: the daemon log holds that many hellos of that role.
hello_count() {
    local found
    found="$(grep -c $'shell-hello\t1\t'"$1"$'\t' "$daemon_log")" || true
    [[ "$found" == "$2" ]]
}

connected() {
    wait_until "main hello $1" hello_count main "$1"
    wait_until "probe hello $1" hello_count probe "$1"
}

closed_count() {
    local found
    found="$(grep -c ' closed$' "$daemon_log")" || true
    [[ "$found" == "$1" ]]
}

extension_is_active() {
    gnome-extensions info "$uuid" | grep -Eq 'State: (ACTIVE|ENABLED)'
}

# Every installed extension but ours; "disabled-extensions" also overrides the ones a session mode switches on.
other_extensions() {
    local directory entry names=""
    local data_directories="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    local IFS=:
    for directory in $data_directories; do
        for entry in "$directory"/gnome-shell/extensions/*/; do
            [[ -d "$entry" ]] || continue
            entry="$(basename "$entry")"
            if [[ "$entry" != "$uuid" && "$entry" =~ ^[A-Za-z0-9._@-]+$ ]]; then
                names+="'$entry', "
            fi
        done
    done
    echo "[${names%, }]"
}

inside() {
    [[ -n "${GESTO_HEADLESS_ROOT:-}" && "$HOME" == "$GESTO_HEADLESS_ROOT/home" ]] \
        || die "--inside is only for run.sh itself"
    trap cleanup EXIT
    trap 'exit 1' INT TERM
    shell_log="$GESTO_HEADLESS_ROOT/shell.log"
    daemon_log="$GESTO_HEADLESS_ROOT/daemon.log"
    : >"$daemon_log"

    local installed="$XDG_DATA_HOME/gnome-shell/extensions/$uuid"
    mkdir -p "$installed"
    cp -R "$extension_source/metadata.json" "$extension_source/extension.js" "$extension_source/lib" "$installed/"
    gsettings set org.gnome.shell disable-user-extensions false
    gsettings set org.gnome.shell enabled-extensions "['$uuid']"
    gsettings set org.gnome.shell disabled-extensions "$(other_extensions)"
    gsettings set org.gnome.shell welcome-dialog-last-shown-version '999'

    gnome-shell --headless --wayland --virtual-monitor 1280x720 >"$shell_log" 2>&1 &
    shell_pid=$!
    wait_until "the extension is active" extension_is_active

    echo "== a daemon that starts later"
    start_daemon later
    connected 1

    echo "== a restarted daemon"
    stop_daemon
    start_daemon restarted
    connected 1

    echo "== disable and enable"
    gnome-extensions disable "$uuid"
    wait_until "both connections closed" closed_count 2
    gnome-extensions enable "$uuid"
    connected 2

    echo "== a lost probe connection"
    stop_daemon
    start_daemon probe --drop-probes
    wait_until "a second probe hello" hello_count probe 2
    sleep 1
    hello_count probe 2 || die "the probe connection is opened again and again"
    hello_count main 1 || die "the main connection was opened again"

    if grep -E "JS ERROR|Gesto: " "$shell_log" | grep -qi gesto; then
        grep -E -A5 "JS ERROR|Gesto: " "$shell_log" >&2
        die "the extension reported errors"
    fi
    echo "OK: all headless tests passed"
}

case "${1:-}" in
    "") outer ;;
    --inside) inside ;;
    *) echo "usage: $0" >&2; exit 64 ;;
esac
