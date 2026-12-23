#!/bin/bash
# Tests the extension inside a real GNOME Shell 46 that draws to a virtual monitor, next to the running desktop.
# A fake daemon stands in for Gesto; Gesto itself is never started. With gesto-testbed (the real daemon code without
# input devices) the focus and a scripted stroke are tested too.
#
# Usage: GestoLinux/GnomeExtension/tests/headless/run.sh
# Needs gnome-shell, dbus-daemon, dbus-run-session, gsettings, gnome-extensions, gdbus and gjs, with a testbed also
# GTK 4.
# GESTO_HEADLESS_TESTBED=<path> is a built gesto-testbed; this script builds nothing:
#     swift build --package-path GestoLinux --product gesto-testbed
#     GESTO_HEADLESS_TESTBED=GestoLinux/.build/debug/gesto-testbed GestoLinux/GnomeExtension/tests/headless/run.sh
# GESTO_HEADLESS_SHOW_LOG=1 prints the last 60 lines of the shell log also when the tests pass, so that warnings
# are seen.
# GESTO_HEADLESS_XWAYLAND=1 lets the shell start XWayland (for tests with X11 apps); without it there is none.
# Untested: in earlier measurements X11 clients hung until the test shell overrode Main.wm._startX11Services, because
# there is no systemd on the test bus. No test needs it yet.
# GESTO_HEADLESS_INPUT=1 (needs a testbed) also tests the triggers with input. It is off by default. Then, and only
# then, the test shell loads a second extension of this folder, input-extension/, which creates a virtual keyboard
# and a virtual pointer with Clutter inside the headless shell and takes commands over the private session bus. The
# section presses Alt, Ctrl, Shift, F9, A, C, T, Tab, Left, Down, Enter, Esc and the left mouse button (and the
# right one in the Brave section), moves the
# pointer and opens and closes the clock menu of the shell, in that shell only:
# the headless shell has its own virtual monitor and seat, so nothing reaches the running desktop, no input
# device of the machine is opened and no uinput device is created. The test windows then print the keys and clicks
# they receive into window.log of the temporary folder. It covers: Alt and click (the question and the wait for the
# release, two strokes while Alt stays held), F9 (press, release, tap, Alt+Tab during the grab, a held mouse button,
# an open shell menu, the grab limit, disabling while held), Ctrl+F9 pressed twice with Ctrl held (the second press
# during the wait for the release: nothing before Ctrl is up, then both actions in order, no grab left), Ctrl+Alt (start after 8 px, release, an open shell menu)
# and what a single modifier and a combination leave to the app.
# It also measures and prints, without judging: the time the extension takes to answer 1000 modifier questions of the
# testbed, and the CPU time of the test shell for 500 pointer movements without and with modifiers alone as the
# trigger (about 10 s together).
# The same section checks the line and the HUD of a stroke: what is on screen during and after it, that a click goes
# through, the teardown at disable() and the style after a new connection, and that a short message goes by itself.
# It measures and prints the paint time of a line of 1536 points across the whole monitor, with and without the
# offscreen redirect (switched by the input extension only), about 3 s together.
# It also covers the help bar and the function menu (opening, Esc, a choice, the screen edge, a new stroke, the window
# going away, disable(), a pause, the daemon going away) and the search menu: a made-up word is selected in a window
# of its own, a stand-in handler writes the web address into a file of the temporary folder instead of a browser
# opening, and "Files" starts the Files app of the system (Nautilus), with the folders of this run only. The word must
# not show up in a log.
# GESTO_HEADLESS_LANGUAGE=de|en|system sets the language of Gesto's own texts in the testbed (its settings file gets
# "language"); the environment of the run stays C.UTF-8, so the shell, gnome-extensions and the other tools keep their
# English texts. Without it Gesto follows the C locale, which is English. A run with de is for the pictures: checks
# on Gesto's English texts are meant for a run without it.
# The file index (tracker-miner-fs-3, localsearch) is silenced for the run with D-Bus service files in the temporary
# folder, so Nautilus cannot start it on the private bus; the end of the run checks that none of it runs.
# GESTO_HEADLESS_AGENT may be a release build or a debug build (the script builds nothing). A release build is made on
# the machine of the run, in GestoLinux/Desktop (the package of the GTK programs):
#   swift build -c release --product gesto-agent    and then GestoLinux/Desktop/.build/release/gesto-agent
# The two builds differ little in the CPU numbers of the Brave section: the time goes into the calls to the
# accessibility bus, not into the code of the agent (measured: about 1.2 s against 1.3 s for the same page).
# GESTO_HEADLESS_BRAVE=<path to brave-browser> and GESTO_HEADLESS_AGENT=<a built gesto-agent> (both are needed, and
# python3) switch on the section "Brave", which is off by default and has a time limit of its own (300 s more). It
# tests the page reading of the agent over AT-SPI (issue #336) with the real browser, all inside the test shell:
# - Accessibility is switched on only on the private session bus of this run, with IsEnabled of org.a11y.Status,
#   before the browser starts (the setting goes to the keyfile of the temporary folder, not to the real one);
# - Brave gets a profile folder of its own in the temporary folder (--user-data-dir) and opens only pages of a web
#   server of python3 that listens on 127.0.0.1 and serves two small test pages from the temporary folder;
# - gesto-agent is started by page-agent.py, which talks to it as the daemon does (page-watch 1 and 0) and prints
#   what it answers. No daemon, no gesto-testbed and no input device is involved.
# - The browser may not reach anything outside this machine: no name resolves except 127.0.0.1, all other traffic
#   would go to a proxy that is not there, and `ss` is asked several times during the run for connections of this
#   run's processes to other addresses than the loopback. One hit fails the test.
# It prints once, for the local test page only and without any text of a node, what the fixtures do not hold yet: the
# path from the registry through the application and the window to the document, with role and state bits of every
# node on it, the number of applications and active windows, how long one read takes, and how long the walk took.
# The same for two tabs (the document of the inactive tab) and for a window with about 15 tabs, with the number of
# nodes the agent's walk reads there (its limit is 400) and one read of the page.
# Brave's temporary files go to a short folder of the run (TMPDIR), not to /tmp.
# With GESTO_HEADLESS_TESTBED and GESTO_HEADLESS_INPUT it also tests the blocking of gestures (Task 17) with the real
# daemon code and the real agent (GESTO_TESTBED_AGENT): a page of the test server's folder /blocked is the only
# entry. On it the mouse button goes through (the scripted stroke does not run), the key F9 stays with the browser,
# the next tab brings the gestures back, and a pause with its resume keeps the block. The logs of those daemons must
# not hold the address.
# The section runs before the testbed section, which ends the session of the test shell.
# It checks: no answer before page-watch 1 (that the agent opens no connection to the accessibility bus before is
# pinned by the source rule in AtspiPageTests, not looked at here); host and path of the first page (without the query);
# the second page after a new tab, without asking again; that no page is reported after page-watch 0; that neither
# the path of a page nor the text of an entry shows up in the agent's or the shell's log. With GESTO_HEADLESS_INPUT
# also the switch back to the first tab (Ctrl+PageUp). It prints, without judging, how often the first page had to
# be asked for, and the memory (Pss_Anon and Pss) of the agent before and during the watch.
# GESTO_HEADLESS_SCREENSHOTS=<existing folder> (needs GESTO_HEADLESS_INPUT) puts PNG pictures of the virtual monitor
# with line and HUD, the help bar, the function menu and the search menu there, to be looked at: overlay-stroke.png,
# overlay-reconnected.png, overlay-curve.png (a line of oblique and curved pieces), overlay-arrow-glow.png, help-bar.png, function-menu.png,
# function-menu-corner.png and search-menu.png. A picture is written to a file of its own and renamed when complete. Nothing else
# is written outside the temporary folder.
#
# What is kept apart from the running session:
# - the environment is built from nothing, so no display, session bus or desktop variable of the session gets in;
# - home, runtime, config, data, cache and state folders are inside one temporary folder;
# - the session bus and the system bus are private daemons of this run. There is no fall back to the real system
#   bus: if the shell does not start without it, the script fails.
# This is not a sandbox: files and sockets outside those variables stay reachable.
#
# Only processes of this run are ended: the process group of `timeout`, which runs everything, and this user's
# processes whose environment holds this run's XDG_RUNTIME_DIR (services that left the group). Nothing is ended by
# name. Only the temporary folder made here is deleted, and it stays if a process of the run is still there.
set -euo pipefail

uuid="gesto@paulp143.github.io"
input_uuid="gesto-test-input@paulp143.github.io"
script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
extension_source="$(cd "$(dirname "$script")/../.." && pwd)"
limit_seconds=300

die() {
    echo "FAIL: $*" >&2
    exit 1
}

# The process group of a process, from /proc: the third field behind the command name, which may hold spaces.
process_group() {
    local stat
    stat="$(cat "/proc/$1/stat" 2>/dev/null)" || return 1
    # shellcheck disable=SC2086  # The fields are split on purpose; they are a letter and numbers.
    set -- ${stat##*) }
    echo "$3"
}

root=""
runner_pid=""
runner_group=""

# Ends what is left of the group of `timeout`: services that the buses or the shell started and did not stop.
end_runner_group() {
    [[ -n "$runner_group" ]] || return 0
    kill -TERM -- "-$runner_group" 2>/dev/null || return 0
    for _ in $(seq 50); do
        kill -0 -- "-$runner_group" 2>/dev/null || return 0
        sleep 0.1
    done
    kill -KILL -- "-$runner_group" 2>/dev/null || true
}

# The parent of a process, from /proc: the second field behind the command name and the state letter.
parent_of() {
    local stat state parent
    stat="$(cat "/proc/$1/stat" 2>/dev/null)" || return 1
    read -r state parent _ <<<"${stat##*) }"
    echo "$parent"
}

# is_descendant_of <pid> <ancestor>: the parent chain of <pid> reaches <ancestor>. Only numbers, never names.
is_descendant_of() {
    local pid="$1" ancestor="$2" steps=0
    while [[ -n "$pid" && "$pid" -gt 1 && "$steps" -lt 64 ]]; do
        [[ "$pid" != "$ancestor" ]] || return 0
        pid="$(parent_of "$pid")" || return 1
        steps=$((steps + 1))
    done
    return 1
}

# Whether a process belongs to this run: /proc/<pid>/environ holds exactly this run's runtime folder (the entries are
# separated by zero bytes), or the process is in the group of `timeout` or below it. The second way is for programs
# that overwrite their environment (Chromium changes its title with setproctitle, which also covers that memory) or
# leave the group.
belongs_to_run() {
    [[ -O "/proc/$1" ]] || return 1
    grep -qzxF -- "XDG_RUNTIME_DIR=$root/runtime" "/proc/$1/environ" 2>/dev/null && return 0
    [[ -n "$runner_pid" ]] || return 1
    [[ "$(process_group "$1")" == "$runner_group" ]] || is_descendant_of "$1" "$runner_pid"
}

processes_of_run() {
    local directory pid
    for directory in /proc/[0-9]*; do
        pid="${directory#/proc/}"
        if belongs_to_run "$pid"; then echo "$pid"; fi
    done
}

# D-Bus services and their helpers can leave the group (a session of their own), so the group is not enough.
end_run_processes() {
    local signal pid
    for signal in TERM KILL; do
        for pid in $(processes_of_run); do
            # Checked again right before the signal: the number may belong to someone else by now.
            if belongs_to_run "$pid"; then
                kill "-$signal" "$pid" 2>/dev/null || true
            fi
        done
        for _ in $(seq 30); do
            [[ -n "$(processes_of_run)" ]] || return 0
            sleep 0.1
        done
    done
    return 1
}

finish() {
    local status=$?
    trap '' INT TERM HUP
    if [[ -n "$runner_pid" ]] && kill -TERM "$runner_pid" 2>/dev/null; then
        # `timeout` passes TERM on to everything and kills after its grace period.
        wait "$runner_pid" 2>/dev/null || true
    fi
    end_runner_group
    # The folder goes last, when nothing writes into it any more.
    if [[ -n "$root" ]]; then
        if end_run_processes; then
            rm -rf --one-file-system -- "$root"
        else
            echo "FAIL: processes of this run are still there, so $root is kept. PIDs:" \
                "$(processes_of_run | tr '\n' ' ')" >&2
            status=1
        fi
    fi
    exit "$status"
}

# silence_file_index <folder>: D-Bus service files of this run's own data folder for the services of the file index
# (tracker-miner-fs-3, localsearch). Nautilus asks for them on the private session bus, and the bus would start them,
# which would index folders and fill the cache. The user's service folder comes before the system's, so these files
# win, and their program is `false`: the start fails and nothing runs. Nothing outside the folder is touched.
silence_file_index() {
    local folder="$1" name
    mkdir -p "$folder"
    for name in org.freedesktop.Tracker3.Miner.Files org.freedesktop.Tracker3.Miner.Files.Control \
        org.freedesktop.Tracker3.Miner.Extract org.freedesktop.Tracker3.Writeback org.freedesktop.LocalSearch3 \
        org.freedesktop.LocalSearch3.Control; do
        printf '[D-BUS Service]\nName=%s\nExec=/bin/false\n' "$name" >"$folder/$name.service"
    done
}

outer() {
    local tool own_group found status=0
    for tool in gnome-shell dbus-daemon dbus-run-session gsettings gnome-extensions gdbus gjs timeout mktemp; do
        command -v "$tool" >/dev/null || die "$tool is missing"
    done
    local testbed="${GESTO_HEADLESS_TESTBED:-}"
    if [[ -n "$testbed" ]]; then
        [[ -f "$testbed" && -x "$testbed" ]] || die "GESTO_HEADLESS_TESTBED is not a program: $testbed"
        testbed="$(cd "$(dirname "$testbed")" && pwd)/$(basename "$testbed")"
    fi
    [[ -z "${GESTO_HEADLESS_INPUT:-}" || -n "$testbed" ]] || die "GESTO_HEADLESS_INPUT needs GESTO_HEADLESS_TESTBED"
    local language="${GESTO_HEADLESS_LANGUAGE:-}"
    case "$language" in
        "" | de | en | system) ;;
        *) die "GESTO_HEADLESS_LANGUAGE is de, en or system: $language" ;;
    esac
    # The section with a real browser: both programs or neither, and python3 for the test pages and the driver.
    local brave="${GESTO_HEADLESS_BRAVE:-}" agent="${GESTO_HEADLESS_AGENT:-}"
    if [[ -n "$brave" || -n "$agent" ]]; then
        [[ -n "$brave" && -n "$agent" ]] || die "GESTO_HEADLESS_BRAVE and GESTO_HEADLESS_AGENT go together"
        command -v python3 >/dev/null || die "python3 is missing"
        command -v ss >/dev/null || die "ss is missing (it shows the connections of the browser)"
        [[ -f "$brave" && -x "$brave" ]] || die "GESTO_HEADLESS_BRAVE is not a program: $brave"
        [[ -f "$agent" && -x "$agent" ]] || die "GESTO_HEADLESS_AGENT is not a program: $agent"
        brave="$(cd "$(dirname "$brave")" && pwd)/$(basename "$brave")"
        agent="$(cd "$(dirname "$agent")" && pwd)/$(basename "$agent")"
        limit_seconds=$((limit_seconds + 300))
    fi
    local screenshots="${GESTO_HEADLESS_SCREENSHOTS:-}"
    if [[ -n "$screenshots" ]]; then
        [[ -n "${GESTO_HEADLESS_INPUT:-}" ]] || die "GESTO_HEADLESS_SCREENSHOTS needs GESTO_HEADLESS_INPUT"
        [[ -d "$screenshots" ]] || die "GESTO_HEADLESS_SCREENSHOTS is not a folder: $screenshots"
        screenshots="$(cd "$screenshots" && pwd)"
    fi
    trap finish EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM
    # /tmp keeps the socket paths short (108 bytes at most).
    root="$(mktemp -d /tmp/gesto-headless.XXXXXX)"
    mkdir "$root/home" "$root/runtime" "$root/config" "$root/data" "$root/cache" "$root/state"
    chmod 0700 "$root/runtime"
    silence_file_index "$root/data/dbus-1/services"

    # An allow list: nothing else of the calling environment gets in.
    env -i \
        PATH="$PATH" USER="${USER:-}" LOGNAME="${LOGNAME:-}" LANG=C.UTF-8 LC_ALL=C.UTF-8 \
        HOME="$root/home" XDG_RUNTIME_DIR="$root/runtime" XDG_CONFIG_HOME="$root/config" \
        XDG_DATA_HOME="$root/data" XDG_CACHE_HOME="$root/cache" XDG_STATE_HOME="$root/state" \
        XDG_DATA_DIRS="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" \
        XDG_SESSION_TYPE=wayland GSETTINGS_BACKEND=keyfile GIO_USE_VFS=local GVFS_DISABLE_FUSE=1 \
        DBUS_SYSTEM_BUS_ADDRESS="unix:path=$root/system-bus" \
        GESTO_HEADLESS_ROOT="$root" GESTO_HEADLESS_XWAYLAND="${GESTO_HEADLESS_XWAYLAND:-}" \
        GESTO_HEADLESS_SHOW_LOG="${GESTO_HEADLESS_SHOW_LOG:-}" GESTO_HEADLESS_TESTBED="$testbed" \
        GESTO_HEADLESS_INPUT="${GESTO_HEADLESS_INPUT:-}" GESTO_HEADLESS_SCREENSHOTS="$screenshots" \
        GESTO_HEADLESS_LANGUAGE="$language" \
        GESTO_HEADLESS_BRAVE="$brave" GESTO_HEADLESS_AGENT="$agent" \
        timeout --kill-after=10 "$limit_seconds" dbus-run-session -- "$script" --inside &
    runner_pid=$!

    # `timeout` makes a group of its own, right after it starts. Only that group is ever signalled, never ours.
    own_group="$(process_group $$)"
    for _ in $(seq 100); do
        found="$(process_group "$runner_pid")" || break
        if [[ "$found" == "$runner_pid" && "$found" != "$own_group" ]]; then
            runner_group="$found"
            break
        fi
        sleep 0.01
    done

    wait "$runner_pid" || status=$?
    runner_pid=""
    return "$status"
}

# Everything below runs on the private session bus with the isolated environment.

shell_pid=""
daemon_pid=""
system_bus_pid=""
window_pid=""
# The section with Brave: the page driver, the browser and the web server of this run.
driver_pid=""
brave_pid=""
web_pid=""

stop_process() {
    local pid="$1"
    [[ -n "$pid" ]] || return 0
    kill "$pid" 2>/dev/null || return 0
    for _ in $(seq 50); do
        if ! kill -0 "$pid" 2>/dev/null; then
            wait "$pid" 2>/dev/null || true
            return 0
        fi
        sleep 0.1
    done
    kill -KILL "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
}

# report_failure: what is known when a test failed, whatever way it failed (a `die`, a timeout of `wait_until`, or
# `set -e` ending the script at a command). Called once, from the EXIT trap, while the shell and the daemon still run.
# The warnings of the shell about actors of Gesto ("gesto-") are printed in full, because the check of the shell log
# at the end does not run after a failure.
failure_reported=0
report_failure() {
    [[ "$failure_reported" == 0 ]] || return 0
    failure_reported=1
    echo "--- daemon log" >&2
    cat "$daemon_log" >&2 || true
    echo "--- end of the shell log" >&2
    tail -n 60 "$shell_log" >&2 || true
    # Not only the end: a warning about an actor of Gesto may be far above it.
    echo "--- every line of the whole shell log that names gesto-" >&2
    grep -F "gesto-" "$shell_log" >&2 || echo "(none)" >&2
    echo "--- critical messages and warnings about an actor of Gesto" >&2
    grep -E "(CRITICAL|WARNING).*gesto-" "$shell_log" >&2 || echo "(none)" >&2
    echo "--- window log" >&2
    cat "$GESTO_HEADLESS_ROOT/window.log" >&2 || true
    echo "--- the agent of the Brave section (reasons and counts only), if it ran" >&2
    tail -n 30 "$GESTO_HEADLESS_ROOT/agent.log" >&2 || true
    echo "--- OverviewActive: $(overview_active 2>&1 || true)" >&2
}

cleanup() {
    local status=$?
    [[ "$status" == 0 ]] || report_failure
    stop_process "$driver_pid"
    stop_process "$brave_pid"
    stop_process "$web_pid"
    stop_process "$window_pid"
    stop_process "$daemon_pid"
    stop_process "$shell_pid"
    stop_process "$system_bus_pid"
}

has_ended() {
    ! kill -0 "$1" 2>/dev/null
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
    # The logs come from `report_failure` in the EXIT trap, like for every other way to fail.
    die "timed out: $description"
}

# The shell starts with the overview open. While it is, Mutter holds back the focus of new windows.
# overview_active: prints "(<true>,)" or "(<false>,)".
overview_active() {
    gdbus call --session --timeout 5 --dest org.gnome.Shell --object-path /org/gnome/Shell \
        --method org.freedesktop.DBus.Properties.Get org.gnome.Shell OverviewActive
}

# set_overview <true|false>: asks the shell to open or close the overview and succeeds once it is so.
set_overview() {
    gdbus call --session --timeout 5 --dest org.gnome.Shell --object-path /org/gnome/Shell \
        --method org.freedesktop.DBus.Properties.Set org.gnome.Shell OverviewActive "<$1>" >/dev/null \
        && [[ "$(overview_active)" == "(<$1>,)" ]]
}

# open_window <application id>
open_window() {
    WAYLAND_DISPLAY=wayland-0 GDK_BACKEND=wayland gjs -m "$(dirname "$script")/window.js" "$1" \
        >>"$GESTO_HEADLESS_ROOT/window.log" 2>&1 &
    window_pid=$!
}

close_window() {
    stop_process "$window_pid"
    window_pid=""
}

# A bus of this run in the place of the system bus. It has no service folders, so nothing is started on it.
start_system_bus() {
    local config="$GESTO_HEADLESS_ROOT/system-bus.conf" socket="$GESTO_HEADLESS_ROOT/system-bus"
    cat >"$config" <<EOF
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
  <type>system</type>
  <listen>unix:path=$socket</listen>
  <auth>EXTERNAL</auth>
  <policy context="default">
    <allow own="*"/>
    <allow send_destination="*"/>
    <allow receive_sender="*"/>
  </policy>
</busconfig>
EOF
    dbus-daemon --config-file="$config" --nofork --nopidfile >"$GESTO_HEADLESS_ROOT/system-bus.log" 2>&1 &
    system_bus_pid=$!
    for _ in $(seq 50); do
        [[ -S "$socket" ]] && return 0
        sleep 0.1
    done
    cat "$GESTO_HEADLESS_ROOT/system-bus.log" >&2 || true
    die "the private system bus did not start"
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
    local IFS=:
    for directory in $XDG_DATA_DIRS; do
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

# The real daemon code against the real extension: a focused window switches the profile, and a scripted stroke
# gives that profile's shortcut. gesto-testbed touches no input device and refuses to run in a login session.
testbed_tests() {
    local strokes="$GESTO_HEADLESS_ROOT/strokes"
    stop_daemon
    mkfifo "$strokes"
    daemon_log="$GESTO_HEADLESS_ROOT/testbed.log"
    XDG_CURRENT_DESKTOP=GNOME WAYLAND_DISPLAY=wayland-0 GESTO_DATA_DIR="$extension_source/../Resources" \
        GESTO_TESTBED_STROKES="$strokes" \
        "$GESTO_HEADLESS_TESTBED" --print-active-app --timeout 90 2>"$daemon_log" &
    daemon_pid=$!
    wait_until "the testbed runs" grep -qF "status: running" "$daemon_log"
    # A request to close the overview does nothing before the shell has finished starting.
    wait_until "the end of the startup animation" grep -qF "GNOME Shell started at" "$shell_log"
    wait_until "the overview is closed" set_overview false
    open_window org.gnome.Nautilus
    wait_until "the profile of the focused window" grep -qF "profile: org.gnome.nautilus" "$daemon_log"
    # "Properties" of the Files profile: Ctrl+I, the evdev codes 29 and 23.
    echo "down up" >"$strokes"
    wait_until "the shortcut of the profile" grep -qF "testbed: stroke modifiers=29 key=23" "$daemon_log"
    if grep -qF "cannot watch the Wayland session" "$daemon_log"; then
        die "the testbed does not see the Wayland session"
    fi
    close_window
    # A window opened under the open overview gets the focus once the overview is closed. When a user starts an app
    # from the overview, the shell closes it; here the script does.
    wait_until "the overview is open" set_overview true
    open_window com.microsoft.VSCode
    wait_until "the overview is closed again" set_overview false
    wait_until "the profile of a window opened under the overview" \
        grep -qF "profile: com.microsoft.VSCode" "$daemon_log"
    close_window
    # The end of the session: with the shell gone, the testbed ends by itself.
    stop_process "$shell_pid"
    shell_pid=""
    wait_until "the testbed ends with the session" has_ended "$daemon_pid"
    daemon_pid=""
}

# Input of the second extension, evdev codes. Alt 56, Ctrl 29, Shift 42, F9 67, C 46, T 20, Tab 15, Left 105.
test_input() {
    gdbus call --session --timeout 5 --dest org.gnome.Shell --object-path /io/github/paulp143/GestoTestInput \
        --method "io.github.paulp143.GestoTestInput.$1" "${@:2}" >/dev/null || die "no test input: $1"
    sleep 0.3
}
press() { test_input Key "$1" true; }
release() { test_input Key "$1" false; }
tap() { press "$1"; release "$1"; }
move() { test_input Move "$1.0" "$2.0"; }

# lines <file> <fixed line> <number>: the file holds that line exactly so often.
lines() {
    local found
    found="$(grep -cxF -- "$2" "$1")" || true
    [[ "$found" == "$3" ]]
}
window_got() { wait_until "the window got $1 ($2)" lines "$GESTO_HEADLESS_ROOT/window.log" "$1" "$2"; }
window_still_has() { lines "$GESTO_HEADLESS_ROOT/window.log" "$1" "$2" || die "the window should have $2 times $1"; }
testbed_logged() { wait_until "the testbed logged $1 ($2)" lines "$daemon_log" "$1" "$2"; }

# language_setting: the setting that gives Gesto the language of GESTO_HEADLESS_LANGUAGE (de or en), with a leading
# comma, or nothing. Only Gesto's own texts change (the testbed reads its settings file): the environment of the run
# stays C.UTF-8, so the texts of the shell, of gnome-extensions and of the other tools stay English and the checks
# on them stay stable. The checks on Gesto's own English texts are meant for a run without this variable.
language_setting() {
    [[ -z "${GESTO_HEADLESS_LANGUAGE:-}" ]] || printf ',"language":"%s"' "$GESTO_HEADLESS_LANGUAGE"
}

# start_testbed <log name> <gestureTrigger as JSON> [more settings, each with a leading comma]: the testbed with
# that trigger and a fresh, focused window.
start_testbed() {
    mkdir -p "$XDG_CONFIG_HOME/gesto"
    printf '{"gestureTrigger":%s%s%s}\n' "$2" "${3:-}" "$(language_setting)" >"$XDG_CONFIG_HOME/gesto/settings.json"
    daemon_log="$GESTO_HEADLESS_ROOT/$1.log"
    XDG_CURRENT_DESKTOP=GNOME WAYLAND_DISPLAY=wayland-0 GESTO_DATA_DIR="$extension_source/../Resources" \
        GESTO_TESTBED_STROKES="$GESTO_HEADLESS_ROOT/strokes" \
        "$GESTO_HEADLESS_TESTBED" --print-active-app --timeout 90 2>"$daemon_log" &
    daemon_pid=$!
    wait_until "the testbed runs" grep -qF "status: running" "$daemon_log"
    wait_until "the probe connection" grep -qF "testbed: probe ready" "$daemon_log"
    : >"$GESTO_HEADLESS_ROOT/window.log"
    GESTO_WINDOW_INPUT_LOG=1 open_window org.gnome.Nautilus
    wait_until "the profile of the focused window" grep -qF "profile: org.gnome.nautilus" "$daemon_log"
    # The window has to be mapped and the watch has to reach the extension.
    sleep 1
}

stop_testbed() {
    close_window
    stop_daemon
}

# end_files_app: ends the Files app (Nautilus) that "Files" of the search menu started, and waits until its name on
# the private session bus is free. Otherwise a later test window with the same application id only activates the
# running app and ends: the test would look at the wrong window and close_window would close nothing. The process is
# found as the owner of the bus name on the private bus, never by its name, and only ended if it belongs to this run.
end_files_app() {
    local name="org.gnome.Nautilus" reply pid
    bus_name_has_owner "$name" || return 0
    reply="$(gdbus call --session --timeout 5 --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
        --method org.freedesktop.DBus.GetConnectionUnixProcessID "$name")" || die "no process for $name"
    # "(uint32 1234,)": the digits of "uint32" must not count.
    [[ "$reply" =~ ^\(uint32\ ([0-9]+),\)$ ]] || die "cannot read the process of $name from: $reply"
    pid="${BASH_REMATCH[1]}"
    is_of_this_run "$pid" || die "the owner of $name does not belong to this run"
    stop_process_of_run "$pid"
    wait_until "the name $name is free" bus_name_is_free "$name"
}

# is_of_this_run <pid>: like belongs_to_run, for the part that runs inside the isolated environment, where the
# runtime folder is in the environment and `root` is not set.
is_of_this_run() {
    [[ -O "/proc/$1" ]] || return 1
    grep -qzxF -- "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR" "/proc/$1/environ" 2>/dev/null && return 0
    # Also by the parent chain, for the programs that overwrite their environment (Chromium).
    is_descendant_of "$1" "$$"
}

bus_name_has_owner() {
    [[ "$(gdbus call --session --timeout 5 --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
        --method org.freedesktop.DBus.NameHasOwner "$1")" == "(true,)" ]]
}

bus_name_is_free() {
    ! bus_name_has_owner "$1"
}

# stop_process_of_run <pid>: like stop_process, for a process that is not a child of this script.
stop_process_of_run() {
    local pid="$1" signal
    for signal in TERM KILL; do
        is_of_this_run "$pid" || return 0
        kill "-$signal" "$pid" 2>/dev/null || return 0
        for _ in $(seq 30); do
            kill -0 "$pid" 2>/dev/null || return 0
            sleep 0.1
        done
    done
}

# count_of <file> <fixed line>
count_of() { grep -cxF -- "$2" "$1" || true; }

# User and system time of the test shell so far, in clock ticks: fields 14 and 15 of its stat file.
shell_ticks() {
    local stat
    stat="$(cat "/proc/$shell_pid/stat")"
    # shellcheck disable=SC2086  # The fields are split on purpose; they are a letter and numbers.
    set -- ${stat##*) }
    echo $((${12} + ${13}))
}

# measure_motion <label>: what 500 pointer movements cost the test shell.
measure_motion() {
    local before after
    before="$(shell_ticks)"
    test_input Sweep 500 8
    sleep 4.5
    after="$(shell_ticks)"
    echo "MEASURED: CPU time of the test shell for 500 pointer movements $1:" \
        "$(((after - before) * 1000 / $(getconf CLK_TCK))) ms"
}

# stroke_step <line>: one step of a scripted stroke of the testbed.
stroke_step() {
    echo "$1" >"$GESTO_HEADLESS_ROOT/strokes"
    sleep 0.3
}

# overlay_has <text>: what the input extension finds on screen of Gesto's overlay.
overlay_has() {
    gdbus call --session --timeout 5 --dest org.gnome.Shell --object-path /io/github/paulp143/GestoTestInput \
        --method io.github.paulp143.GestoTestInput.Describe | grep -qF -- "$1"
}

# picture <name>: with GESTO_HEADLESS_SCREENSHOTS, a PNG of the virtual monitor in that folder.
picture() {
    [[ -n "${GESTO_HEADLESS_SCREENSHOTS:-}" ]] || return 0
    local file="$GESTO_HEADLESS_ROOT/$1.png"
    test_input Shot "$file"
    wait_until "the picture $1" test -s "$file"
    cp -- "$file" "$GESTO_HEADLESS_SCREENSHOTS/$1.png"
}

# frame_times_warm_up: both variants once, without printing. The first frames after the start of the shell carry
# one-time costs (shaders, buffers), which would otherwise land on the variant that is measured first.
frame_times_warm_up() {
    local redirected
    for redirected in true false; do
        gdbus call --session --timeout 8 --dest org.gnome.Shell --object-path /io/github/paulp143/GestoTestInput \
            --method io.github.paulp143.GestoTestInput.FrameTimes "$redirected" glow >/dev/null || die "no warm-up frames"
    done
}

# frame_times <true|false> <none|arrow|glow> <label>: the times to place and paint of 192 frames with 8 new points each, up to 1536 points across the
# whole monitor, with or without the offscreen redirect of the line, and without effects, with the arrow or with
# arrow and glow. The target is p99 and the slowest frame with thinning below 16 ms (with glow only reported).
frame_times() {
    local answer
    answer="$(gdbus call --session --timeout 8 --dest org.gnome.Shell \
        --object-path /io/github/paulp143/GestoTestInput \
        --method io.github.paulp143.GestoTestInput.FrameTimes "$1" "$2")" || die "no frame times $3"
    answer="${answer#"('"}"
    echo "MEASURED: paint time of the line $3: ${answer%"',)"}"
}

# A short message goes by itself, and a newer one replaces the wait of the older one.
text_tests() {
    echo "== a short message"
    test_input Text "test message" 1000
    test_input Text "test message" 2500
    sleep 1
    overlay_has "pieces=0 hud=visible" || die "the older message hid the newer one"
    wait_until "the message is gone" overlay_has "pieces=0 hud=hidden"
}

# A stroke down and to the right, as far as a HUD and a line of two pieces.
draw_stroke() {
    move 300 200
    stroke_step "begin"
    stroke_step "show down"
    move 300 500
    stroke_step "point"
    move 700 500
    stroke_step "point"
    stroke_step "show down right"
    wait_until "the line and the HUD" overlay_has "pieces=2 hud=visible"
}

# A stroke along an arc, with pieces that are neither horizontal nor vertical: first up and to the right, then
# across and down again. Six pieces, each far longer than the smallest piece the line draws.
draw_curve() {
    local point
    move 200 600
    stroke_step "begin"
    stroke_step "show up right"
    for point in "300 500" "420 430" "560 400" "700 420" "800 500" "840 620"; do
        move "${point%% *}" "${point##* }"
        stroke_step "point"
    done
    wait_until "the curve and the HUD" overlay_has "pieces=6 hud=visible"
}

overlay_tests() {
    echo "== the line and the HUD"
    # Without the arrow, so that the pieces of the line can be counted; the arrow has its own section below.
    start_testbed overlay '"secondaryButtonDrag"' ',"trailStyle":{"width":12,"color":"#E01B24"},"trailEffects":{"arrow":false}'
    draw_stroke
    overlay_has "background-color: #E01B24" || die "the line does not have the set colour"
    picture overlay-stroke
    # Line and HUD take no clicks.
    test_input Button true
    test_input Button false
    window_got "click" 1
    stroke_step "end down right"
    wait_until "nothing left after the stroke" overlay_has "pieces=0 hud=hidden"

    echo "== disable() in the middle of a stroke"
    draw_stroke
    gnome-extensions disable "$uuid"
    wait_until "nothing left after disable()" overlay_has "pieces=0 hud=none"
    stroke_step "end down right"
    gnome-extensions enable "$uuid"
    testbed_logged "testbed: probe ready" 2
    sleep 1

    echo "== the style after a new connection"
    draw_stroke
    overlay_has "background-color: #E01B24" || die "the new connection did not get the style"
    picture overlay-reconnected
    stroke_step "end down right"
    wait_until "nothing left after the stroke" overlay_has "pieces=0 hud=hidden"

    echo "== a line of oblique and curved pieces"
    draw_curve
    picture overlay-curve
    stroke_step "end down right"
    wait_until "nothing left after the curve" overlay_has "pieces=0 hud=hidden"
    stop_testbed

    echo "== the arrow and the glow"
    start_testbed effects '"secondaryButtonDrag"' ',"trailEffects":{"glow":true}'
    move 300 200
    stroke_step "begin"
    stroke_step "show down"
    move 300 500
    stroke_step "point"
    move 700 500
    stroke_step "point"
    wait_until "the line with its two layers of glow" overlay_has "glow=2"
    picture overlay-arrow-glow
    gnome-extensions disable "$uuid"
    wait_until "no glow left after disable()" overlay_has "glow=0"
    overlay_has "pieces=0 hud=none" || die "the line stayed after disable()"
    stroke_step "end down right"
    gnome-extensions enable "$uuid"
    testbed_logged "testbed: probe ready" 2
    stop_testbed
}

# A stand-in for the browser, the only handler for web addresses of this run: it writes the address into a file.
stub_browser() {
    local handler="$GESTO_HEADLESS_ROOT/browser.sh"
    cat >"$handler" <<'HANDLER'
#!/bin/sh
printf '%s\n' "$1" >>"$(dirname "$0")/opened"
HANDLER
    chmod +x "$handler"
    mkdir -p "$XDG_DATA_HOME/applications" "$XDG_CONFIG_HOME"
    printf '%s\n' "[Desktop Entry]" "Type=Application" "Name=Gesto test browser" "Exec=$handler %u" \
        "MimeType=x-scheme-handler/http;x-scheme-handler/https;" \
        >"$XDG_DATA_HOME/applications/gesto-test-browser.desktop"
    printf '%s\n' "[Default Applications]" "x-scheme-handler/http=gesto-test-browser.desktop" \
        "x-scheme-handler/https=gesto-test-browser.desktop" >"$XDG_CONFIG_HOME/mimeapps.list"
}

# The function menu of the Files profile and the help bar. Enter is 28, Esc 1, Down 108.
function_menu_tests() {
    local down_right_down="down right down" first_entry="testbed: stroke modifiers=29 key=49"
    echo "== the help bar"
    start_testbed menu '"secondaryButtonDrag"' ',"helpBarDurationSeconds":3'
    wait_until "the help bar" overlay_has "help=visible"
    picture help-bar
    wait_until "the help bar goes by itself" overlay_has "help=none"

    echo "== the function menu"
    move 640 360
    stroke_step "$down_right_down"
    wait_until "the function menu" overlay_has "menu=open"
    picture function-menu
    # The menu takes the keyboard while the window stays the focused one, so nothing closes it.
    sleep 1
    overlay_has "menu=open" || die "the menu closed by itself"
    tap 1
    wait_until "Esc closes the menu" overlay_has "menu=none"
    tap 46
    window_got "key 99" 1
    stroke_step "$down_right_down"
    wait_until "the function menu again" overlay_has "menu=open"
    tap 108
    tap 28
    testbed_logged "$first_entry" 1
    overlay_has "menu=none" || die "the menu stayed after the choice"

    echo "== the function menu at the edge of the screen, and a new stroke"
    move 1279 719
    stroke_step "$down_right_down"
    wait_until "the menu in the corner" overlay_has "menu=open"
    picture function-menu-corner
    stroke_step "begin"
    wait_until "a new stroke closes the menu" overlay_has "menu=none"
    stroke_step "end down"

    echo "== the window goes away under the menu"
    stroke_step "$down_right_down"
    wait_until "the menu" overlay_has "menu=open"
    close_window
    wait_until "the menu went with the window" overlay_has "menu=none"
    : >"$GESTO_HEADLESS_ROOT/window.log"
    GESTO_WINDOW_INPUT_LOG=1 open_window org.gnome.Nautilus
    sleep 1

    echo "== disable() under the menu"
    stroke_step "$down_right_down"
    wait_until "the menu" overlay_has "menu=open"
    gnome-extensions disable "$uuid"
    wait_until "no menu after disable()" overlay_has "menu=none"
    # And no grab: the key reaches the window.
    tap 46
    window_got "key 99" 1
    gnome-extensions enable "$uuid"
    testbed_logged "testbed: probe ready" 2
    sleep 1

    echo "== a pause under the menu"
    stroke_step "$down_right_down"
    wait_until "the menu" overlay_has "menu=open"
    printf '{"gesturesEnabled":false%s}\n' "$(language_setting)" >"$XDG_CONFIG_HOME/gesto/settings.json"
    wait_until "no menu in a pause" overlay_has "menu=none"
    printf '{"gesturesEnabled":true%s}\n' "$(language_setting)" >"$XDG_CONFIG_HOME/gesto/settings.json"
    testbed_logged "status: running" 2

    echo "== the daemon goes away under the menu"
    stroke_step "$down_right_down"
    wait_until "the menu" overlay_has "menu=open"
    stop_daemon
    wait_until "no menu without a daemon" overlay_has "menu=none"
    close_window
}

# The search menu with the text selected in a window of its own, a stand-in browser and the Files app of the system,
# which only sees the folders of this run. The word is made up; it must not show up in a log.
search_menu_tests() {
    local word="gestotest"
    echo "== the search menu without a selection"
    start_testbed search '"secondaryButtonDrag"'
    close_window
    GESTO_WINDOW_SELECTION="$word" open_window io.github.paulp143.GestoSelection
    wait_until "the window with the word" grep -qF "wm_class=io.github.paulp143.GestoSelection" "$daemon_log"
    sleep 1
    move 640 360
    stroke_step "down right"
    sleep 1
    overlay_has "menu=none" || die "a menu without selected text"

    echo "== a web search"
    press 29
    tap 30
    release 29
    stroke_step "down right"
    wait_until "the search menu" overlay_has "menu=open"
    picture search-menu
    tap 1
    wait_until "Esc closes the search menu" overlay_has "menu=none"
    [[ ! -e "$GESTO_HEADLESS_ROOT/opened" ]] || die "a dismissed menu opened an address"
    stroke_step "down right"
    wait_until "the search menu" overlay_has "menu=open"
    tap 108
    tap 28
    wait_until "the address at the stand-in browser" grep -qF "google.com/search?q=$word" "$GESTO_HEADLESS_ROOT/opened"

    echo "== the Files row"
    stroke_step "down right"
    wait_until "the search menu" overlay_has "menu=open"
    # The seventh row, after the six web searches.
    for _ in $(seq 7); do
        tap 108
    done
    tap 28
    testbed_logged "search: typed into Files" 1
    lines "$daemon_log" "testbed: stroke modifiers=29 key=33" 1 || die "no Ctrl+F before the text"
    lines "$daemon_log" "testbed: typed key" "${#word}" || die "not the whole word was typed"
    if grep -qF -- "$word" "$daemon_log" "$shell_log"; then
        die "the selected text is in a log"
    fi
    stop_testbed
    # The Files window stays after the test; the next test window with its application id would only activate it.
    end_files_app
}

# The triggers with real input from virtual devices of the test shell. Keyvals: F9 65478, c 99, t 116, Left 65361.
input_tests() {
    local f9='{"key":67,"label":"F9"}' shortcut="testbed: stroke modifiers=29 key=23"
    stop_daemon
    [[ -p "$GESTO_HEADLESS_ROOT/strokes" ]] || mkfifo "$GESTO_HEADLESS_ROOT/strokes"
    wait_until "the end of the startup animation" grep -qF "GNOME Shell started at" "$shell_log"
    wait_until "the overview is closed" set_overview false

    overlay_tests
    text_tests
    frame_times_warm_up
    frame_times true none "with offscreen redirect"
    frame_times false none "without offscreen redirect"
    frame_times true arrow "with the arrow"
    frame_times true glow "with arrow and glow"

    echo "== Alt and click"
    start_testbed alt-click '"optionPrimaryButtonDrag"'
    echo "down up" >"$GESTO_HEADLESS_ROOT/strokes"
    testbed_logged "testbed: press passed through" 1
    press 56
    echo "down up" >"$GESTO_HEADLESS_ROOT/strokes"
    sleep 0.5
    # The shortcut waits for Alt to come up.
    lines "$daemon_log" "$shortcut" 0 || die "the shortcut ran while Alt was held"
    release 56
    testbed_logged "$shortcut" 1
    tap 46
    window_got "key 99" 1

    echo "== two strokes while Alt stays held"
    press 56
    echo "down up" >"$GESTO_HEADLESS_ROOT/strokes"
    sleep 0.5
    lines "$daemon_log" "$shortcut" 1 || die "the shortcut ran while Alt was held"
    # A second press runs nothing: both actions wait until Alt comes up, and then run.
    echo "down up" >"$GESTO_HEADLESS_ROOT/strokes"
    sleep 0.5
    lines "$daemon_log" "$shortcut" 1 || die "the first shortcut ran while Alt was held"
    release 56
    testbed_logged "$shortcut" 3

    echo "== measurements"
    echo "measure" >"$GESTO_HEADLESS_ROOT/strokes"
    wait_until "the answers to 1000 questions" grep -qF "testbed: 1000 questions" "$daemon_log"
    echo "MEASURED: $(grep -F "testbed: 1000 questions" "$daemon_log")"
    measure_motion "with a mouse button as the trigger"
    stop_testbed

    echo "== F9 alone"
    start_testbed key "$f9"
    press 67
    testbed_logged "testbed: trigger down" 1
    # Other keys do not reach the app while the trigger is held.
    tap 46
    window_still_has "key 99" 0
    release 67
    testbed_logged "testbed: trigger up" 1
    # A tap without a stroke: the app gets the key once, and the grab is gone.
    window_got "key 65478" 1
    tap 46
    window_got "key 99" 1
    # The binding is back after the replay.
    tap 67
    testbed_logged "testbed: trigger down" 2
    window_got "key 65478" 2

    echo "== Alt+Tab during the grab"
    press 67
    testbed_logged "testbed: trigger down" 3
    press 56
    tap 15
    # A window switcher above the grab would get the release of F9 instead.
    release 67
    testbed_logged "testbed: trigger up" 3
    release 56

    # The replay of the last case has to be in before the next one is counted.
    window_got "key 65478" 3

    echo "== F9 while a mouse button is held"
    move 640 360
    test_input Button true
    press 67
    lines "$daemon_log" "testbed: trigger down" 3 || die "a stroke started with a held mouse button"
    release 67
    test_input Button false
    # Printed, not judged: Mutter may drop the playback of a key that is still held.
    echo "MEASURED: F9 reached the app $(count_of "$GESTO_HEADLESS_ROOT/window.log" "key 65478") times (3 before)"

    echo "== F9 with a shell menu open"
    test_input Menu true
    press 67
    release 67
    lines "$daemon_log" "testbed: trigger down" 3 || die "the key started a stroke under a shell menu"
    test_input Menu false

    echo "== the limit of the grab"
    press 67
    testbed_logged "testbed: trigger down" 4
    sleep 11
    testbed_logged "testbed: trigger cancelled" 1
    tap 46
    window_got "key 99" 2
    release 67

    echo "== disabling while the key is held"
    press 67
    testbed_logged "testbed: trigger down" 5
    gnome-extensions disable "$uuid"
    wait_until "the testbed lost the extension" grep -qF "testbed: probe gone" "$daemon_log"
    release 67
    tap 46
    window_got "key 99" 3
    gnome-extensions enable "$uuid"
    stop_testbed

    echo "== Ctrl+F9 pressed twice with Ctrl held"
    start_testbed ctrl-key '{"key":67,"label":"F9","modifiers":["control"]}'
    press 29
    press 67
    testbed_logged "testbed: trigger down" 1
    release 67
    testbed_logged "testbed: trigger up" 1
    # A stroke that ends while Ctrl is held: its action waits for Ctrl to come up, in a grab of the extension.
    echo "down up" >"$GESTO_HEADLESS_ROOT/strokes"
    sleep 0.5
    lines "$daemon_log" "$shortcut" 0 || die "the shortcut ran while Ctrl was held"
    # The second press of F9, Ctrl still held, reaches the extension while the wait holds the keyboard: the second
    # stroke begins, and nothing is sent, because Ctrl is still held.
    press 67
    testbed_logged "testbed: trigger down" 2
    sleep 0.5
    lines "$daemon_log" "$shortcut" 0 || die "the first shortcut ran while Ctrl was held"
    release 67
    testbed_logged "testbed: trigger up" 2
    # Another gesture, so that the order shows: Copy (Ctrl+C) of the Files profile.
    local copy="testbed: stroke modifiers=29 key=46"
    echo "left down" >"$GESTO_HEADLESS_ROOT/strokes"
    sleep 0.5
    lines "$daemon_log" "$shortcut" 0 || die "a shortcut ran while Ctrl was held"
    lines "$daemon_log" "$copy" 0 || die "the second shortcut ran while Ctrl was held"
    release 29
    testbed_logged "$shortcut" 1
    testbed_logged "$copy" 1
    local order
    order="$(grep -nxF -e "$shortcut" -e "$copy" "$daemon_log" | cut -d: -f2- | paste -sd '|' -)"
    [[ "$order" == "$shortcut|$copy" ]] || die "the shortcuts ran in the wrong order: $order"
    # No grab is left: the keys reach the app.
    tap 46
    window_got "key 99" 1

    echo "== Ctrl+F9 tapped while an action waits for Ctrl"
    press 29
    echo "down up" >"$GESTO_HEADLESS_ROOT/strokes"
    sleep 0.5
    lines "$daemon_log" "$shortcut" 1 || die "the shortcut ran while Ctrl was held"
    local downs keys
    downs="$(count_of "$daemon_log" "testbed: trigger down")"
    keys="$(count_of "$GESTO_HEADLESS_ROOT/window.log" "key 65478")"
    # No movement: the key is played back, and the wait that follows must not catch it.
    tap 67
    window_got "key 65478" $((keys + 1))
    sleep 1
    lines "$daemon_log" "testbed: trigger down" $((downs + 1)) || die "the played key started strokes of its own"
    window_still_has "key 65478" $((keys + 1))
    lines "$daemon_log" "$shortcut" 1 || die "the waiting shortcut ran while Ctrl was held"
    release 29
    testbed_logged "$shortcut" 2
    sleep 0.5
    lines "$daemon_log" "$shortcut" 2 || die "the waiting shortcut ran more than once"
    stop_testbed

    echo "== Ctrl+Alt"
    start_testbed combination '{"modifiers":["control","option"]}'
    move 600 300
    press 29
    press 56
    # Without movement the app gets its shortcuts.
    tap 20
    window_got "key 116" 1
    move 601 300
    move 605 300
    lines "$daemon_log" "testbed: trigger down" 0 || die "a stroke started within 8 px"
    move 640 300
    testbed_logged "testbed: trigger down" 1
    release 56
    testbed_logged "testbed: trigger up" 1
    release 29
    tap 46
    window_got "key 99" 1
    # A movement without the keys does not start anything, and Alt alone and Shift stay normal.
    move 700 300
    press 56
    move 760 300
    release 56
    press 42
    tap 105
    release 42
    window_got "key 65361" 1
    lines "$daemon_log" "testbed: trigger down" 1 || die "a stroke started without the keys"
    measure_motion "with modifiers alone as the trigger"

    echo "== Ctrl+Alt with a shell menu open"
    test_input Menu true
    press 29
    press 56
    move 600 300
    move 660 300
    release 56
    release 29
    test_input Menu false
    sleep 1
    # Whether a stroke starts above the menu or not: every one has ended and no grab is left.
    [[ "$(count_of "$daemon_log" "testbed: trigger down")" == "$(count_of "$daemon_log" "testbed: trigger up")" ]] \
        || die "a stroke did not end under a shell menu"
    tap 46
    window_got "key 99" 2
    stop_testbed

    echo "== Alt alone over an open window switcher"
    start_testbed switcher '{"modifiers":["option"]}'
    local first_window="$window_pid"
    # A second window, so that Alt+Tab has something to switch to; it is focused, the first one comes back.
    open_window org.gnome.TextEditor
    sleep 1
    # The pointer stays near the bottom of the monitor: over the switcher in the middle, a movement would select the
    # entry below the pointer, and the release of Alt would activate that one.
    move 600 650
    press 56
    # Alt+Tab opens the window switcher; while Alt is held its keys belong to the switcher.
    tap 15
    sleep 0.5
    move 600 650
    move 640 650
    picture window-switcher
    release 56
    sleep 1
    # No stroke started over the switcher, and the switch went back to the first window, which gets the key.
    lines "$daemon_log" "testbed: trigger down" 0 || die "a stroke started over the window switcher"
    wait_until "the first window is in front again" lines "$daemon_log" "profile: org.gnome.nautilus" 2
    tap 46
    window_got "key 99" 1
    stop_process "$first_window"
    stop_testbed

    echo "== a single modifier"
    start_testbed single '{"modifiers":["control"]}'
    press 29
    tap 46
    window_got "key 99" 1
    move 601 301
    move 640 301
    testbed_logged "testbed: trigger down" 1
    # As measured (S7c): after the movement the app loses shortcut and click until the key comes up.
    tap 46
    test_input Button true
    test_input Button false
    window_still_has "key 99" 1
    window_still_has "click" 0
    release 29
    testbed_logged "testbed: trigger up" 1
    test_input Button true
    test_input Button false
    window_got "click" 1
    stop_testbed

    function_menu_tests
    # Last of these: it starts the Files app of the system, which it ends again at its end (end_files_app), so that
    # the window with the same application id of the next section is a window of its own.
    search_menu_tests
}

# No program of the file index runs in this run (see silence_file_index). Only looked at, nothing is ended by name.
check_no_file_index() {
    local directory pid name
    for directory in /proc/[0-9]*; do
        pid="${directory#/proc/}"
        is_of_this_run "$pid" || continue
        name="$(cat "$directory/comm" 2>/dev/null)" || continue
        case "$name" in
            tracker-miner* | localsearch* | tracker-extract*) die "the file index runs: $name (process $pid)" ;;
            *) ;;
        esac
    done
}

# driver_send <command of page-agent.py>
driver_send() {
    printf '%s\n' "$1" >&8
}

# driver_read <variable>: the next line the driver printed, empty after the time of `read` if it prints nothing.
driver_read() {
    read -r -t "$2" "$1" <&9 || printf -v "$1" '%s' "got: driver silent"
}

# driver_get <seconds>: the next line of the agent as page-agent.py prints it ("got: ..."), "got: none" after that
# long, or "got: driver silent" if the driver itself does not answer.
driver_get() {
    local line=""
    driver_send "get $1"
    driver_read line "$(($1 + 5))"
    echo "$line"
}

# cpu_ms <pid>: user and system time of a process so far, in milliseconds (0 if it is gone). Only builtins of the
# shell, so reading it is fast: it is read inside a measuring window.
clock_ticks=""
cpu_ms() {
    local stat
    [[ -n "$clock_ticks" ]] || clock_ticks="$(getconf CLK_TCK)"
    IFS= read -r stat <"/proc/$1/stat" 2>/dev/null || { echo 0; return; }
    # shellcheck disable=SC2086  # The fields are split on purpose; they are a letter and numbers.
    set -- ${stat##*) }
    echo $(((${12} + ${13}) * 1000 / clock_ticks))
}

# browser_processes: the processes of the browser (it and everything below it) now. Slow, because it looks at every
# process of the machine, so it is called before a measuring window, never inside one.
browser_processes() {
    local directory pid
    for directory in /proc/[0-9]*; do
        pid="${directory#/proc/}"
        if is_descendant_of "$pid" "$brave_pid"; then echo "$pid"; fi
    done
}

# cpu_sum_ms <pid>...: the CPU time of these processes together; fast.
cpu_sum_ms() {
    local pid total=0
    for pid in "$@"; do total=$((total + $(cpu_ms "$pid"))); done
    echo "$total"
}

# measure_window <seconds> <agent pid> <browser pids...>: waits that long and sets measured_wall_ms, measured_agent_ms,
# measured_browser_ms, measured_reads and measured_quick for it. The times are taken right before and right after the
# wait, with nothing else in between.
measured_wall_ms=0
measured_agent_ms=0
measured_browser_ms=0
measured_reads=0
measured_quick=0
measure_window() {
    local seconds="$1" agent="$2" before_agent before_browser before_wall before_reads before_quick
    shift 2
    before_reads="$(count_reads)"
    before_quick="$(count_quick_checks)"
    before_agent="$(cpu_ms "$agent")"
    before_browser="$(cpu_sum_ms "$@")"
    before_wall=$((${EPOCHREALTIME/./} / 1000))
    sleep "$seconds"
    measured_agent_ms=$(($(cpu_ms "$agent") - before_agent))
    measured_browser_ms=$(($(cpu_sum_ms "$@") - before_browser))
    measured_wall_ms=$((${EPOCHREALTIME/./} / 1000 - before_wall))
    measured_reads=$(($(count_reads) - before_reads))
    measured_quick=$(($(count_quick_checks) - before_quick))
}

# report_window <title>: prints the numbers of the last window, also as a share of one core.
report_window() {
    echo "MEASURED: $1: $measured_wall_ms ms of wall time, CPU time of the agent $measured_agent_ms ms" \
        "($((measured_agent_ms * 1000 / measured_wall_ms)) per mille of one core), of the browser $measured_browser_ms ms" \
        "($((measured_browser_ms * 1000 / measured_wall_ms)) per mille), $measured_reads full reads of the page," \
        "$measured_quick quick checks"
}

# count_quick_checks: the quick checks after a new title that the agent wrote a diagnostic line for.
count_quick_checks() {
    local found
    found="$(grep -c "page-diagnostic .* quick-check " "$GESTO_HEADLESS_ROOT/agent.log")" || true
    echo "$found"
}

# count_reads: the reads of the page that the agent wrote a diagnostic line for (reasons and counts, no address).
count_reads() {
    local found
    found="$(grep -c "page-diagnostic .* read " "$GESTO_HEADLESS_ROOT/agent.log")" || true
    echo "$found"
}

# page_is <wanted line without "got: ">: asks for the page and waits at most 3 s for the answer. The first answers
# may be "page-none" while the browser still builds its tree, so the caller asks again.
page_is() {
    driver_send 'send page-watch\t1\t1'
    last_driver_line="$(driver_get 3)"
    [[ "$last_driver_line" == "got: $1" ]]
}
last_driver_line=""

# report_page_failure <requests>: what is known when the first page was not reported, printed only now, because the
# tree dump may wake the tree of the browser itself and so spoil what it is meant to find out. No address of a page
# but the local test page's, no text of any node.
report_page_failure() {
    echo "--- the first page was not reported after $1 requests" >&2
    echo "last answer of the driver: $last_driver_line" >&2
    echo "--- the agent's reasons and counts (connection, events missing as a bit mask, reason of each read)" >&2
    grep -F "page-diagnostic" "$GESTO_HEADLESS_ROOT/agent.log" | tail -n 30 >&2 || true
    echo "--- the rest of agent.log" >&2
    grep -vF "page-diagnostic" "$GESTO_HEADLESS_ROOT/agent.log" | tail -n 30 >&2 || true
    echo "--- brave.log" >&2
    tail -n 40 "$GESTO_HEADLESS_ROOT/brave.log" >&2 || true
    echo "--- the window in focus of the shell" >&2
    gdbus call --session --timeout 5 --dest org.gnome.Shell --object-path /io/github/paulp143/GestoTestInput \
        --method io.github.paulp143.GestoTestInput.FocusedWindow >&2 || true
    echo "--- the tree of the active window (a11y-dump: application, state bits, node count of the whole window)" >&2
    timeout 30 python3 "$(dirname "$script")/a11y-dump.py" >&2 || echo "the tree dump failed ($?)" >&2
    echo "--- end" >&2
}

# net_sample: looks at the connections of the processes of this run, now. Every connected socket whose peer is not
# on this machine's loopback is written to the file net-offenders of the run. Only what `ss` shows without root: the
# sockets of this user's processes. Listening and unconnected sockets (peer "*") are not connections.
#
# Which process belongs to the run is decided by `is_of_this_run`: the environment, and the chain of parents, because
# Chromium overwrites the memory behind /proc/<pid>/environ with its title. As a positive control, a sample must also
# see a process below the browser with a connection to the test server of this run (brave_web_port): if none ever
# does, or if `ss` fails, the test fails, as it could not have seen anything.
net_samples=0
brave_web_port=""
net_sample() {
    local netid state local_address peer process host pid output
    net_samples=$((net_samples + 1))
    if ! output="$(ss -H -tunp 2>/dev/null)"; then
        echo "ss failed" >>"$GESTO_HEADLESS_ROOT/net-errors"
        return 0
    fi
    while read -r netid state _ _ local_address peer process; do
        [[ "$peer" != *":*" ]] || continue
        [[ "$process" =~ pid=([0-9]+) ]] || continue
        pid="${BASH_REMATCH[1]}"
        is_of_this_run "$pid" || continue
        host="${peer%:*}"
        case "$host" in
            127.0.0.1 | "[::1]" | "[::ffff:127.0.0.1]")
                if [[ -n "$brave_pid" && "$peer" == "127.0.0.1:$brave_web_port" ]] && is_descendant_of "$pid" "$brave_pid"; then
                    echo "$netid $state" >>"$GESTO_HEADLESS_ROOT/net-brave-seen"
                fi
                continue
                ;;
            *) ;;
        esac
        echo "$netid $state $local_address -> $peer ${process%%,fd*}" >>"$GESTO_HEADLESS_ROOT/net-offenders"
    done <<<"$output"
}

# check_no_outside_connections: fails if any sample saw a connection to another address than the loopback, if `ss`
# failed, or if no sample ever saw the browser talk to the test server (the positive control).
check_no_outside_connections() {
    if [[ -s "$GESTO_HEADLESS_ROOT/net-errors" ]]; then
        die "ss failed during the run, so the connections were not looked at"
    fi
    if [[ -s "$GESTO_HEADLESS_ROOT/net-offenders" ]]; then
        echo "--- connections of this run to other addresses than the loopback" >&2
        sort -u "$GESTO_HEADLESS_ROOT/net-offenders" >&2
        die "a process of this run connected to another address than the loopback"
    fi
    [[ -s "$GESTO_HEADLESS_ROOT/net-brave-seen" ]] \
        || die "no sample saw a process of the browser with a connection to the test server: the check sees nothing"
    echo "MEASURED: $net_samples samples of the connections of this run: none to another address than the loopback," \
        "the browser was seen $(wc -l <"$GESTO_HEADLESS_ROOT/net-brave-seen") times talking to the test server"
}

# The page reading of the agent over AT-SPI with a real Brave (issue #336). Only with GESTO_HEADLESS_BRAVE and
# GESTO_HEADLESS_AGENT. The test pages come from a web server of this run on 127.0.0.1, the browser has a profile
# folder of its own, and accessibility is switched on only on the private session bus, before the browser starts.
brave_flags=()
brave_tmp=""

# run_brave <address>...: Brave with the flags of the run, on the display of the test shell, and its temporary files in
# a short folder of the run: Brave makes /tmp/org.chromium.Chromium.* otherwise, outside the run's folder, and its
# sockets have to stay within the 108 bytes of a socket path.
run_brave() {
    TMPDIR="$brave_tmp" WAYLAND_DISPLAY=wayland-0 "$GESTO_HEADLESS_BRAVE" "${brave_flags[@]}" "$@"
}

# open_brave_page <path and query> <text that the web server logs for it>: a new tab in the running Brave, which
# becomes the active one, once the browser has asked the server for it. `site_port` is the port of the test server.
site_port=""
open_brave_page() {
    run_brave "http://127.0.0.1:$site_port$1" >/dev/null 2>&1 &
    local opener=$!
    wait_until "the browser asked for $2" grep -qF -- "$2" "$GESTO_HEADLESS_ROOT/web.log"
    wait "$opener" 2>/dev/null || true
}

# open_brave_window <path and query> <text that the web server logs for it>: a new window of the running Brave, in
# front once the browser has asked the server for the page.
open_brave_window() {
    run_brave --new-window "http://127.0.0.1:$site_port$1" >/dev/null 2>&1 &
    local opener=$!
    wait_until "the browser asked for $2" grep -qF -- "$2" "$GESTO_HEADLESS_ROOT/web.log"
    wait "$opener" 2>/dev/null || true
}

# switch_window: the next window, with Alt+Esc (the shell's cycle-windows), and a moment for the focus to settle.
switch_window() {
    press 56
    tap 1
    release 56
    sleep 1
}

# open_context_menu: a real right click in the page of the browser in front, which opens its context menu.
open_context_menu() {
    move 640 500
    test_input SecondaryButton true
    test_input SecondaryButton false
    sleep 1
}

# allowed_reports_at_least <n>: the testbed said "gestures blocked false" at least n times; counted anew at every call.
allowed_reports_at_least() {
    local found
    found="$(grep -cxF 'testbed: gestures blocked false' "$daemon_log")" || true
    [[ "$found" -ge "$1" ]]
}

# testbed_reads, testbed_path_checks, testbed_checks: what the agent of the testbed wrote a diagnostic line for (into the
# log of the testbed, whose standard error it inherits). A full read walks a window (every read line but those that
# end with reason=path-check, which only checked the way to the page); a path check is such a read or a check of its
# own; checks are the path and quick checks of their own.
testbed_reads() {
    local found
    found="$(grep "page-diagnostic .* read " "$daemon_log" | grep -vc "reason=path-check")" || true
    echo "$found"
}
testbed_path_checks() {
    local found
    found="$(grep -cE "page-diagnostic .*( read reason=path-check | path-check confirmed=)" "$daemon_log")" || true
    echo "$found"
}
testbed_checks() {
    local found
    found="$(grep -cE "page-diagnostic .* (path|quick)-check " "$daemon_log")" || true
    echo "$found"
}

# last_verdict_is <true|false>: the last thing the testbed said about the block.
last_verdict_is() {
    [[ "$(grep -E '^testbed: gestures blocked ' "$daemon_log" | tail -n 1)" == "testbed: gestures blocked $1" ]]
}

# testbed_agent_pid: the gesto-agent below the running testbed, nothing if there is none.
testbed_agent_pid() {
    local directory pid
    for directory in /proc/[0-9]*; do
        pid="${directory#/proc/}"
        if is_descendant_of "$pid" "$daemon_pid" && [[ "$(cat "$directory/comm" 2>/dev/null)" == gesto-agent ]]; then
            echo "$pid"
            return
        fi
    done
}

# start_blocking_testbed <log name> <gestureTrigger as JSON>: the testbed with the real agent next to it (the agent is
# what reads the page), the switch on, and the link of the test server's folder /blocked as the only entry. No window
# of its own is opened: the browser in front is the window the daemon sees.
start_blocking_testbed() {
    mkdir -p "$XDG_CONFIG_HOME/gesto"
    printf '{"gestureTrigger":%s,"disabledSites":[{"host":"127.0.0.1","path":"/blocked"}],"linuxSiteBlockingEnabled":true%s}\n' \
        "$2" "$(language_setting)" >"$XDG_CONFIG_HOME/gesto/settings.json"
    [[ -p "$GESTO_HEADLESS_ROOT/strokes" ]] || mkfifo "$GESTO_HEADLESS_ROOT/strokes"
    daemon_log="$GESTO_HEADLESS_ROOT/$1.log"
    XDG_CURRENT_DESKTOP=GNOME WAYLAND_DISPLAY=wayland-0 GESTO_DATA_DIR="$extension_source/../Resources" \
        GESTO_TESTBED_STROKES="$GESTO_HEADLESS_ROOT/strokes" GESTO_TESTBED_AGENT="$GESTO_HEADLESS_AGENT" \
        GESTO_PAGE_DIAGNOSTICS=1 \
        "$GESTO_HEADLESS_TESTBED" --print-active-app --timeout 240 2>"$daemon_log" &
    daemon_pid=$!
    wait_until "the testbed runs" grep -qF "status: running" "$daemon_log"
    wait_until "the probe connection" grep -qF "testbed: probe ready" "$daemon_log"
}

# stroke_count: the shortcuts that the testbed sent (an action ran).
stroke_count() {
    local found
    found="$(grep -c '^testbed: stroke ' "$daemon_log")" || true
    echo "$found"
}

# reload_count: the times the testbed sent Ctrl+R (modifier 29, key 19), the shortcut of Reload in the Brave profile.
reload_count() {
    local found
    found="$(grep -cxF 'testbed: stroke modifiers=29 key=19' "$daemon_log")" || true
    echo "$found"
}

# reload_count_is <n>: a function, so that wait_until counts again at every try (a command substitution in its
# arguments would be evaluated once, before the first try).
reload_count_is() {
    [[ "$(reload_count)" == "$1" ]]
}

# blocked_reports_at_least <n>: the testbed said "gestures blocked true" at least n times; counted anew at every call.
blocked_reports_at_least() {
    local found
    found="$(grep -cxF 'testbed: gestures blocked true' "$daemon_log")" || true
    [[ "$found" -ge "$1" ]]
}

# The daemon with the real agent and the real Brave: a blocked page gives back the mouse button and the key, the
# next tab brings the gestures back, and a pause and its resume keep the block. Local test pages only.
site_block_tests() {
    local strokes="$GESTO_HEADLESS_ROOT/strokes" number=0
    # "left up" is Reload in the profile of Brave (Ctrl+R: modifier 29, key 19). "down up" has no action there, so it
    # would never show anything; every check below counts exactly this shortcut and no other one.
    echo "== control: the stroke runs on a page that is not blocked"
    start_blocking_testbed blocked-button '"secondaryButtonDrag"'
    wait_until "the profile of the browser" grep -qiF "profile: brave" "$daemon_log"
    echo "left up" >"$strokes"
    wait_until "Reload ran on a page that is not blocked" reload_count_is 1
    [[ "$(stroke_count)" == 1 ]] || die "another shortcut than Reload was sent"

    echo "== a blocked page: the mouse button goes through"
    open_brave_page "/blocked/page.html?n=1" "n=1"
    wait_until "the page in front is blocked" grep -qxF "testbed: gestures blocked true" "$daemon_log"
    echo "left up" >"$strokes"
    testbed_logged "testbed: press passed through" 1
    sleep 1
    [[ "$(stroke_count)" == 1 ]] || die "a gesture ran on a blocked page"

    echo "== the next tab brings the gestures back"
    open_brave_page "/one.html?n=2" "n=2"
    wait_until "the page in front is allowed" grep -qxF "testbed: gestures blocked false" "$daemon_log"
    echo "left up" >"$strokes"
    wait_until "Reload ran again on the page that is not blocked" reload_count_is 2
    [[ "$(stroke_count)" == 2 ]] || die "another shortcut than Reload was sent"

    echo "== a pause and its resume keep the block"
    open_brave_page "/blocked/page.html?n=3" "n=3"
    wait_until "the page in front is blocked again" blocked_reports_at_least 2
    number="$(stroke_count)"
    printf '{"gestureTrigger":"secondaryButtonDrag","disabledSites":[{"host":"127.0.0.1","path":"/blocked"}],"linuxSiteBlockingEnabled":true,"gesturesEnabled":false%s}\n' \
        "$(language_setting)" >"$XDG_CONFIG_HOME/gesto/settings.json"
    testbed_logged "status: paused" 1
    printf '{"gestureTrigger":"secondaryButtonDrag","disabledSites":[{"host":"127.0.0.1","path":"/blocked"}],"linuxSiteBlockingEnabled":true%s}\n' \
        "$(language_setting)" >"$XDG_CONFIG_HOME/gesto/settings.json"
    testbed_logged "status: running" 2
    echo "left up" >"$strokes"
    testbed_logged "testbed: press passed through" 2
    sleep 1
    [[ "$(stroke_count)" == "$number" && "$(reload_count)" == "$number" ]] \
        || die "a gesture ran on a blocked page after a pause"
    stop_daemon
    net_sample

    # A real right click on the blocked page opens the context menu of the browser, a window of its own without a
    # document, which becomes the active one. The testbed reads no devices, so the click reaches only the browser; the
    # scripted press that follows is the one the daemon sees, and it makes the daemon ask again while the menu is open.
    # The block has to stay, also after the menu closed, which raises no event.
    echo "== a blocked page: the context menu of a right click keeps the block"
    start_blocking_testbed blocked-menu '"secondaryButtonDrag"'
    wait_until "the page in front is blocked" grep -qxF "testbed: gestures blocked true" "$daemon_log"
    # The agent keeps a page only once the read after the answer to the daemon's question found it, so the click
    # does not come at once.
    sleep 1
    # Which events the browser sends when its menu opens and closes: names, roles and counts, nothing else. Only the
    # agent's four events are subscribed by Gesto; this measurement is for deciding whether another one would help.
    python3 "$(dirname "$script")/a11y-events.py" 8 >"$GESTO_HEADLESS_ROOT/menu-events.log" 2>&1 &
    local events_pid=$!
    sleep 1
    open_context_menu
    echo "left up" >"$strokes"
    sleep 2
    # Everything that says what happened is printed before the first check, so that a failure shows it.
    echo "MEASURED: the windows while the context menu of the page is open (roles and state bits, no texts):"
    python3 "$(dirname "$script")/a11y-dump.py" --windows || echo "MEASURED: the windows could not be read"
    picture blocked-context-menu
    # Without this the check below could pass because the click opened nothing: said, not asserted, because what the
    # agent sees while the menu is open is what this section is there to find out.
    # The kept page must have been looked at under the menu (by the way to it, or by reading its window); without
    # this the checks below could pass because the click opened nothing.
    grep -qE "page-diagnostic .*(reason=(window-below|path-check)| path-check )" "$daemon_log" \
        || die "the agent saw nothing of a context menu: check the picture, the click may have missed"
    echo "MEASURED: what the agent and the daemon said while the menu was open:"
    grep -F "page-diagnostic" "$daemon_log" || echo "(no diagnostic line)"
    lines "$daemon_log" "testbed: gestures blocked false" 0 || die "the context menu took the block away"
    testbed_logged "testbed: press passed through" 1
    tap 1
    sleep 2
    echo "MEASURED: what the agent and the daemon said after Esc closed the menu:"
    grep -F "page-diagnostic" "$daemon_log" || echo "(no diagnostic line)"
    lines "$daemon_log" "testbed: gestures blocked false" 0 || die "closing the context menu took the block away"
    echo "left up" >"$strokes"
    testbed_logged "testbed: press passed through" 2
    sleep 1
    [[ "$(stroke_count)" == 0 ]] || die "a gesture ran on a blocked page after its context menu"
    wait "$events_pid" 2>/dev/null || true
    echo "MEASURED: events while the context menu was opened and closed (event, role, count):"
    cat "$GESTO_HEADLESS_ROOT/menu-events.log"

    # A blocked page that nobody touches must cost nothing: no chain of reads that goes on by itself.
    echo "== a blocked page left alone for 15 s: at most two full reads"
    local reads_before
    reads_before="$(testbed_reads)"
    sleep 15
    echo "MEASURED: $(($(testbed_reads) - reads_before)) full reads in 15 s without input, by cause:"
    grep -oE " read .* cause=[a-z-]+" "$daemon_log" | grep -v "reason=path-check" | tail -n +"$((reads_before + 1))" \
        | grep -oE "cause=[a-z-]+" | sort | uniq -c || echo "(none)"
    [[ $(($(testbed_reads) - reads_before)) -le 2 ]] || die "full reads went on without any input"

    # What ten right clicks on the blocked page cost the agent: each opens the context menu, the scripted press is what
    # the daemon sees of it, Esc closes it.
    echo "== ten right clicks on the blocked page: CPU time of the agent"
    local agent_pid checks_before paths_before cpu_before click full
    agent_pid="$(testbed_agent_pid)"
    [[ -n "$agent_pid" ]] || die "no agent process below the testbed"
    reads_before="$(testbed_reads)"
    checks_before="$(testbed_checks)"
    paths_before="$(testbed_path_checks)"
    cpu_before="$(cpu_ms "$agent_pid")"
    for click in $(seq 10); do
        open_context_menu
        echo "left up" >"$strokes"
        sleep 0.5
        tap 1
        sleep 1
    done
    local spent=$(($(cpu_ms "$agent_pid") - cpu_before))
    full=$(($(testbed_reads) - reads_before))
    echo "MEASURED: $click right clicks: $spent ms of CPU time of the agent, $((spent / click)) ms per click," \
        "$full full reads, $(($(testbed_path_checks) - paths_before)) path checks," \
        "$(($(testbed_checks) - checks_before)) checks of their own (path and quick)"
    echo "MEASURED: the diagnostic lines of the last two clicks:"
    grep -F "page-diagnostic" "$daemon_log" | tail -n 16
    [[ "$full" -le 3 ]] || die "$full full reads for $click right clicks on a page that did not change"
    lines "$daemon_log" "testbed: gestures blocked false" 0 || die "the block did not hold over ten right clicks"

    # The page kept for the menu must not outlive the page: navigation while a menu is open, and after it. Nobody works
    # on a page while its menu is open, so the block under the menu is only measured; after Esc a press must end it at
    # the latest (it is passed through and makes the daemon ask again), and the next press runs the gesture.
    echo "== another page while the context menu is open: the block is gone after Esc and a press at the latest"
    open_context_menu
    open_brave_page "/one.html?menu=1" "menu=1"
    sleep 1
    echo "MEASURED: the windows with another page opened while the menu is open (roles and state bits, no texts):"
    python3 "$(dirname "$script")/a11y-dump.py" --windows || echo "MEASURED: the windows could not be read"
    picture blocked-menu-new-page
    if lines "$daemon_log" "testbed: gestures blocked false" 0; then
        echo "MEASURED: still blocked while the menu is open"
    else
        echo "MEASURED: the block is gone already while the menu is open"
    fi
    tap 1
    sleep 1
    echo "left up" >"$strokes"
    sleep 2
    echo "MEASURED: what the agent and the daemon said after Esc and a press:"
    grep -F "page-diagnostic" "$daemon_log" || echo "(no diagnostic line)"
    wait_until "the block is gone after Esc and a press" allowed_reports_at_least 1
    local reloads
    reloads="$(reload_count)"
    echo "left up" >"$strokes"
    wait_until "the gesture runs on the page opened under the menu" reload_count_is $((reloads + 1))
    open_brave_page "/blocked/page.html?menu=2" "menu=2"
    wait_until "the page is blocked again" blocked_reports_at_least 2
    echo "== another page after the context menu was closed lifts the block"
    sleep 1
    open_context_menu
    tap 1
    sleep 1
    lines "$daemon_log" "testbed: gestures blocked false" 1 || die "a context menu opened and closed took the block away"
    open_brave_page "/one.html?menu=3" "menu=3"
    wait_until "the block is gone on the page opened after the menu" allowed_reports_at_least 2
    open_brave_page "/blocked/page.html?menu=4" "menu=4"
    wait_until "the page is blocked once more" blocked_reports_at_least 3
    echo "MEASURED: what the agent and the daemon said in the whole section:"
    grep -F "page-diagnostic" "$daemon_log" || echo "(no diagnostic line)"
    # No menu stays open for the next section: Esc closes one, and does nothing on a page without one.
    tap 1
    stop_daemon
    net_sample

    echo "== a blocked page: the key goes through"
    start_blocking_testbed blocked-key '{"key":67,"label":"F9"}'
    wait_until "the page in front is blocked" grep -qxF "testbed: gestures blocked true" "$daemon_log"
    # The key is given back to the browser: the daemon does not see it.
    tap 67
    sleep 1
    lines "$daemon_log" "testbed: trigger down" 0 || die "the key started a stroke on a blocked page"
    open_brave_page "/one.html?n=4" "n=4"
    wait_until "the page in front is allowed" grep -qxF "testbed: gestures blocked false" "$daemon_log"
    # Bound again after the switch: the key starts a stroke.
    sleep 1
    tap 67
    testbed_logged "testbed: trigger down" 1
    stop_daemon
    net_sample

    # Two windows of the browser, one with a blocked page and one without, switched with Alt+Esc (cycles through the
    # windows directly, also those of one app). The window that is not in front has its own state ACTIVE; the verdict
    # must follow the window in front, with the mouse button as the trigger and with the key.
    echo "== two browser windows: switching between a blocked and an allowed page (mouse button)"
    open_brave_page "/blocked/page.html?w=1" "w=1"
    open_brave_window "/one.html?w=2" "w=2"
    start_blocking_testbed windows-button '"secondaryButtonDrag"'
    wait_until "the profile of the browser" grep -qiF "profile: brave" "$daemon_log"
    echo "left up" >"$strokes"
    wait_until "Reload ran in the window that is not blocked" reload_count_is 1
    switch_window
    wait_until "the blocked window is in front" grep -qxF "testbed: gestures blocked true" "$daemon_log"
    echo "left up" >"$strokes"
    testbed_logged "testbed: press passed through" 1
    sleep 1
    [[ "$(reload_count)" == 1 ]] || die "a gesture ran in the blocked window"
    switch_window
    wait_until "the other window is in front and not blocked" grep -qxF "testbed: gestures blocked false" "$daemon_log"
    echo "left up" >"$strokes"
    wait_until "Reload ran again in the window that is not blocked" reload_count_is 2

    # The state ACTIVE can lag behind fast changes; whatever the agent read on the way, the block has to fit the
    # window that ends up in front. Three changes without a pause end at the blocked window, one more at the other.
    echo "== two browser windows: fast changes without a pause"
    local change
    for change in 1 2 3; do
        press 56
        tap 1
        release 56
    done
    sleep 3
    echo "MEASURED: what the agent and the daemon said after $change fast changes:"
    grep -F "page-diagnostic" "$daemon_log" | tail -n 16
    last_verdict_is true || die "the block does not fit the blocked window after fast changes"
    switch_window
    sleep 2
    last_verdict_is false || die "the block does not fit the other window after fast changes"
    stop_daemon
    net_sample

    echo "== two browser windows: switching between a blocked and an allowed page (key F9)"
    start_blocking_testbed windows-key '{"key":67,"label":"F9"}'
    wait_until "the profile of the browser" grep -qiF "profile: brave" "$daemon_log"
    sleep 1
    tap 67
    testbed_logged "testbed: trigger down" 1
    switch_window
    wait_until "the blocked window is in front" grep -qxF "testbed: gestures blocked true" "$daemon_log"
    tap 67
    sleep 1
    lines "$daemon_log" "testbed: trigger down" 1 || die "the key started a stroke in the blocked window"
    switch_window
    wait_until "the other window is in front and not blocked" grep -qxF "testbed: gestures blocked false" "$daemon_log"
    sleep 1
    tap 67
    testbed_logged "testbed: trigger down" 2
    stop_daemon
    net_sample

    # A right click at once after the window of the blocked page came to the front: the menu may be open before the
    # agent has confirmed the page. The event of the window that becomes active again after Esc reads it anew, so the
    # block holds without any further press.
    echo "== a right click at once after the blocked window came to the front"
    start_blocking_testbed windows-menu '"secondaryButtonDrag"'
    wait_until "the profile of the browser" grep -qiF "profile: brave" "$daemon_log"
    sleep 1
    lines "$daemon_log" "testbed: gestures blocked true" 0 || die "the window in front should be the one that is allowed"
    move 640 500
    press 56
    tap 1
    release 56
    test_input SecondaryButton true
    test_input SecondaryButton false
    sleep 1
    tap 1
    sleep 2
    echo "MEASURED: what the agent and the daemon said:"
    grep -F "page-diagnostic" "$daemon_log" || echo "(no diagnostic line)"
    last_verdict_is true || die "the page is not blocked after a right click at once after the window change"
    stop_daemon
    net_sample
    # The next section starts from nothing: no pipe and no settings file of these cases are left for it.
    rm -f -- "$strokes" "$XDG_CONFIG_HOME/gesto/settings.json"
    local log
    for log in "$GESTO_HEADLESS_ROOT"/blocked-*.log "$GESTO_HEADLESS_ROOT"/windows-*.log; do
        if grep -qF -e "/blocked/page" -e "127.0.0.1" "$log"; then
            die "the address of the page is in the log $(basename "$log")"
        fi
    done
}

brave_tests() {
    local root="$GESTO_HEADLESS_ROOT" site="$GESTO_HEADLESS_ROOT/site" profile="$GESTO_HEADLESS_ROOT/brave-profile"
    local web_log="$GESTO_HEADLESS_ROOT/web.log" brave_log="$GESTO_HEADLESS_ROOT/brave.log"
    local agent_log="$GESTO_HEADLESS_ROOT/agent.log" port line attempts
    [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]] || die "there is no private session bus"
    echo "== Brave: the page of the window in front, read by the agent"
    wait_until "the end of the startup animation" grep -qF "GNOME Shell started at" "$shell_log"
    wait_until "the overview is closed" set_overview false
    brave_tmp="$root/t"
    mkdir -p "$site/blocked" "$profile" "$brave_tmp"
    printf '<!doctype html><title>Gesto blocked</title><h1>blocked</h1>\n' >"$site/blocked/page.html"
    printf '<!doctype html><title>Gesto page one</title><h1>one</h1><a href="login.html">two</a>\n' >"$site/one.html"
    printf '<!doctype html><title>Gesto login</title><input id="u" value="gestoentrytext">%s\n' \
        '<input id="p" type="password" value="gestopassword">' >"$site/login.html"

    python3 -u "$(dirname "$script")/web-server.py" "$site" >"$web_log" 2>&1 &
    web_pid=$!
    wait_until "the web server" grep -q "port [0-9]" "$web_log"
    port="$(sed -n 's/.*port \([0-9][0-9]*\).*/\1/p' "$web_log" | head -n 1)"
    [[ -n "$port" ]] || die "no port of the web server"
    brave_web_port="$port"
    site_port="$port"

    # Only on the private bus: the setting goes to the keyfile of this run's folder. Before the browser starts,
    # because Brave builds its tree for AT-SPI only when it starts with accessibility on.
    gdbus call --session --timeout 15 --dest org.a11y.Bus --object-path /org/a11y/bus \
        --method org.freedesktop.DBus.Properties.Set org.a11y.Status IsEnabled "<true>" >/dev/null \
        || die "cannot switch accessibility on at the private bus"

    # The browser must not reach anything but this machine: --disable-background-networking is not enough for
    # Brave (its own services, filter lists, updates and statistics), so no name resolves except 127.0.0.1, and every
    # other connection would go to a proxy that is not there (127.0.0.1, port 9; loopback is never proxied). The
    # samples of net_sample show whether anything still tried.
    brave_flags=(--user-data-dir="$profile" --no-first-run --no-default-browser-check --password-store=basic
        --disable-sync --disable-background-networking --disable-component-update --disable-domain-reliability
        --no-pings --disable-brave-update --ozone-platform=wayland
        --host-resolver-rules="MAP * ~NOTFOUND , EXCLUDE 127.0.0.1" --proxy-server="socks5://127.0.0.1:9")
    : >"$GESTO_HEADLESS_ROOT/net-offenders"
    run_brave "http://127.0.0.1:$port/one.html" >"$brave_log" 2>&1 &
    brave_pid=$!
    wait_until "the browser asked for the first page" grep -q "GET /one.html" "$web_log"
    sleep 2
    net_sample

    # The driver takes its commands from one pipe and answers into another: descriptors 8 and 9 of this shell. The
    # order of the opens matters: the driver opens its input first, so this side opens that one first.
    mkfifo "$root/driver-in" "$root/driver-out"
    python3 "$(dirname "$script")/page-agent.py" "$GESTO_HEADLESS_AGENT" "$agent_log" \
        <"$root/driver-in" >"$root/driver-out" &
    driver_pid=$!
    exec 8>"$root/driver-in"
    exec 9<"$root/driver-out"
    line="$(driver_get 20)"
    [[ "$line" == "got: ready"* ]] || die "the agent did not say ready: $line"
    echo "== no answer before page-watch 1"
    [[ "$(driver_get 3)" == "got: none" ]] || die "the agent said something without being asked"
    driver_send "pss"
    driver_read line 5
    echo "MEASURED: agent memory before the watch, $line"

    echo "== the first page"
    attempts=0
    until page_is 'page\t1\t127.0.0.1\t/one.html'; do
        attempts=$((attempts + 1))
        if [[ "$attempts" -ge 10 ]]; then
            report_page_failure "$attempts"
            die "the first page was not reported after $attempts requests"
        fi
    done
    echo "MEASURED: the first page was reported after $((attempts + 1)) requests of page-watch 1"
    driver_send "pss"
    driver_read line 5
    echo "MEASURED: agent memory during the watch, $line"
    # One read as the daemon would see it, and the tree on the way to the page, for the local test page only. This
    # is what the fixtures of GestoLinux/Tests/Fixtures/atspi do not hold yet (their README lists it). No text of any
    # node is printed, only roles, state bits, counts, the application name and the address of the test page.
    driver_send "ask 5"
    driver_read line 10
    echo "MEASURED: one read of the page, $line"
    echo "--- the tree on the way to the page (the local test page; no texts)"
    timeout 30 python3 "$(dirname "$script")/a11y-dump.py" || echo "MEASURED: the tree dump failed ($?)"
    echo "--- end of the tree"
    net_sample

    echo "== a new tab is reported without asking again"
    open_brave_page "/login.html?secret=gestoquery" "GET /login.html"
    attempts=0
    until [[ "$(driver_get 3)" == 'got: page\t1\t127.0.0.1\t/login.html' ]]; do
        attempts=$((attempts + 1))
        [[ "$attempts" -lt 5 ]] || die "the second page was not reported"
    done
    net_sample
    # With two tabs the inactive tab's document is on record too (its state bits, no texts).
    echo "--- the tree with two tabs (the local test pages; no texts)"
    timeout 30 python3 "$(dirname "$script")/a11y-dump.py" || echo "MEASURED: the tree dump failed ($?)"
    echo "--- end of the tree"

    if [[ -n "${GESTO_HEADLESS_INPUT:-}" ]]; then
        echo "== back to the first tab (Ctrl+PageUp)"
        press 29
        tap 104
        release 29
        attempts=0
        until [[ "$(driver_get 3)" == 'got: page\t1\t127.0.0.1\t/one.html' ]]; do
            attempts=$((attempts + 1))
            [[ "$attempts" -lt 5 ]] || die "the switch back was not reported"
        done
    fi

    # How many nodes the walk of the agent needs in a window with about 15 tabs; the limit is 400. A window that needs
    # more is still read: the page found by then is reported if it is the only one. Only the numbers.
    echo "== a window with about 15 tabs"
    local tab
    for tab in $(seq 13); do
        open_brave_page "/one.html?tab=$tab" "tab=$tab"
    done
    sleep 1
    echo "--- the tree with 15 tabs (the local test pages; no texts)"
    timeout 30 python3 "$(dirname "$script")/a11y-dump.py" || echo "MEASURED: the tree dump failed ($?)"
    echo "--- end of the tree"
    driver_send "ask 5"
    driver_read line 10
    echo "MEASURED: one read of the page with 15 tabs, $line"

    # A page whose title changes five times a second raises an event each time. The agent drops the events of other
    # apps, and with the same page again and again it lengthens its pause up to a second. Printed: the reads, and the CPU
    # time of the agent and of the whole browser, for about 10 s; and a new tab must still be reported quickly.
    echo "== a page whose title changes five times a second"
    printf '<!doctype html><title>t</title><script>let n=0;setInterval(()=>{document.title="tick "+(++n)},200)</script>\n' \
        >"$site/ticker.html"
    open_brave_page "/ticker.html" "GET /ticker.html"
    attempts=0
    until page_is 'page\t1\t127.0.0.1\t/ticker.html'; do
        attempts=$((attempts + 1))
        [[ "$attempts" -lt 10 ]] || { report_page_failure "$attempts"; die "the page with the ticking title was not reported"; }
    done
    driver_send "pid"
    driver_read line 5
    local agent_pid="${line#pid: }" log_lines browser_pids idle_agent idle_wall
    [[ "$agent_pid" =~ ^[0-9]+$ ]] || die "the driver did not name the agent's process: $line"
    # The processes of the browser are listed before the windows (the listing is slow); each window then takes its
    # numbers right before and right after its sleep, and prints them with the real wall time.
    read -r -a browser_pids <<<"$(browser_processes | tr '\n' ' ')"
    [[ "${#browser_pids[@]}" -gt 0 ]] || die "no process of the browser was found"
    # First without the watch: the ticking page and the browser alone, and the agent connected to nothing (page-watch
    # 0 closes its connection). That is what the watch costs on top of it.
    driver_send 'send page-watch\t0\t8'
    sleep 3
    measure_window 10 "$agent_pid" "${browser_pids[@]}"
    report_window "a page whose title changes five times a second, without page-watch"
    idle_agent="$measured_agent_ms"
    idle_wall="$measured_wall_ms"
    attempts=0
    until page_is 'page\t1\t127.0.0.1\t/ticker.html'; do
        attempts=$((attempts + 1))
        [[ "$attempts" -lt 10 ]] || { report_page_failure "$attempts"; die "the ticking page was not reported again"; }
    done
    log_lines="$(wc -l <"$agent_log")"
    # The first window holds the start (the pauses of 100, 200, 400 and 800 ms), the second the steady state.
    measure_window 10 "$agent_pid" "${browser_pids[@]}"
    report_window "the same page with page-watch 1, the first 10 s"
    measure_window 10 "$agent_pid" "${browser_pids[@]}"
    report_window "the same page with page-watch 1, the next 10 s"
    local on_top=$((measured_agent_ms * 1000 / measured_wall_ms - idle_agent * 1000 / idle_wall))
    echo "MEASURED: what the watch costs on top in the steady state: agent $on_top per mille of one core"
    local pause reads_at
    for pause in 100 200 400 800 1000; do
        reads_at="$(tail -n +"$((log_lines + 1))" "$agent_log" | grep -c "page-diagnostic .* read .* pause=$pause ")" || true
        echo "MEASURED: full reads after a pause of $pause ms, in both windows: $reads_at"
    done
    driver_send "ask 5"
    driver_read line 10
    echo "MEASURED: one read while the title ticks, $line"
    open_brave_page "/one.html?after=ticker" "after=ticker"
    attempts=0
    until [[ "$(driver_get 3)" == 'got: page\t1\t127.0.0.1\t/one.html' ]]; do
        attempts=$((attempts + 1))
        [[ "$attempts" -lt 3 ]] || die "a new tab was not reported within about a second while the title ticks"
    done
    net_sample

    echo "== no page after page-watch 0"
    driver_send 'send page-watch\t0\t2'
    sleep 1
    open_brave_page "/one.html?again=1" "again=1"
    [[ "$(driver_get 4)" == "got: none" ]] || die "a page was reported after page-watch 0"
    net_sample

    # The driver and its agent are done; the blocking cases start the agent through the daemon.
    driver_send "quit"
    wait "$driver_pid" 2>/dev/null || true
    driver_pid=""
    exec 8>&- 9<&-
    if [[ -n "${GESTO_HEADLESS_TESTBED:-}" && -n "${GESTO_HEADLESS_INPUT:-}" ]]; then
        site_block_tests
    else
        echo "NOT TESTED: gestures on a blocked page with the daemon (needs GESTO_HEADLESS_TESTBED and GESTO_HEADLESS_INPUT)"
    fi
    # Every section leaves nothing for the next one: no pipe of strokes, no settings with the blocking on.
    rm -f -- "$GESTO_HEADLESS_ROOT/strokes" "$XDG_CONFIG_HOME/gesto/settings.json"

    echo "== neither the address nor the text of an entry is in a log"
    for secret in "login.html" "gestoquery" "gestoentrytext" "gestopassword"; do
        if grep -qF -- "$secret" "$agent_log" "$shell_log"; then
            die "$secret is in the log of the agent or the shell"
        fi
    done

    net_sample
    check_no_outside_connections
    stop_process "$brave_pid"
    brave_pid=""
    stop_process "$web_pid"
    web_pid=""
}

# The extension must not have logged anything, and no script error of the shell may come from it.
check_shell_log() {
    # Printed, not judged: the case with a held mouse button may cause it.
    grep -F "Received multiple virtual" "$shell_log" || true
    if grep -F "Gesto: " "$shell_log" >&2; then
        die "the extension reported errors"
    fi
    # A critical message or a warning of the toolkit about one of Gesto's actors (all are named "gesto-...") is an
    # error too: an actor that was measured or allocated outside the stage.
    if grep -E "(CRITICAL|WARNING).*gesto-" "$shell_log" >&2; then
        die "the shell reported a critical message or a warning about an actor of Gesto"
    fi
    if grep -A15 -F "JS ERROR" "$shell_log" | grep -qF "$uuid"; then
        grep -A15 -F "JS ERROR" "$shell_log" >&2
        die "a script error of the shell names the extension"
    fi
}

inside() {
    [[ -n "${GESTO_HEADLESS_ROOT:-}" && "$HOME" == "$GESTO_HEADLESS_ROOT/home" \
        && "${DBUS_SYSTEM_BUS_ADDRESS:-}" == "unix:path=$GESTO_HEADLESS_ROOT/system-bus" ]] \
        || die "--inside is only for run.sh itself"
    trap cleanup EXIT
    trap 'exit 1' TERM HUP
    shell_log="$GESTO_HEADLESS_ROOT/shell.log"
    daemon_log="$GESTO_HEADLESS_ROOT/daemon.log"
    : >"$daemon_log"
    : >"$shell_log"
    start_system_bus

    local installed="$XDG_DATA_HOME/gnome-shell/extensions/$uuid"
    mkdir -p "$installed"
    cp -R "$extension_source/metadata.json" "$extension_source/extension.js" "$extension_source/lib" "$installed/"
    gsettings set org.gnome.shell disable-user-extensions false
    local enabled="['$uuid']"
    if [[ -n "${GESTO_HEADLESS_INPUT:-}" ]]; then
        cp -R "$(dirname "$script")/input-extension" "$XDG_DATA_HOME/gnome-shell/extensions/$input_uuid"
        enabled="['$uuid', '$input_uuid']"
        stub_browser
        # Files is started by the private bus: it needs the display of the test shell.
        gdbus call --session --timeout 5 --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
            --method org.freedesktop.DBus.UpdateActivationEnvironment \
            "{'WAYLAND_DISPLAY':'wayland-0','GDK_BACKEND':'wayland'}" >/dev/null
    fi
    gsettings set org.gnome.shell enabled-extensions "$enabled"
    gsettings set org.gnome.shell disabled-extensions "$(other_extensions)"
    gsettings set org.gnome.shell welcome-dialog-last-shown-version '999'
    # Without this the Control key alone starts the pointer locator, which later tests would trigger.
    gsettings set org.gnome.mutter locate-pointer-key ""

    local options=(--headless --wayland --virtual-monitor 1280x720)
    [[ -n "${GESTO_HEADLESS_XWAYLAND:-}" ]] || options+=(--no-x11)
    gnome-shell "${options[@]}" >"$shell_log" 2>&1 &
    shell_pid=$!
    wait_until "the extension is active (did gnome-shell start with the private system bus? see the shell log; \
this script never uses the real system bus)" extension_is_active

    echo "== a daemon that starts later"
    start_daemon later
    connected 1
    # The reporter: without any window it says so, and the layout of the session follows the welcome.
    wait_until "focus-none after the welcome" grep -q ' focus-none$' "$daemon_log"
    wait_until "the layout after the welcome" grep -q $' layout\t' "$daemon_log"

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

    if [[ -n "${GESTO_HEADLESS_INPUT:-}" ]]; then
        input_tests
        rm -f -- "$GESTO_HEADLESS_ROOT/strokes" "$XDG_CONFIG_HOME/gesto/settings.json"
    else
        echo "NOT TESTED: triggers with input (GESTO_HEADLESS_INPUT is not set)"
    fi

    # The Brave section needs the test shell and its session, so it comes before `testbed_tests`, which ends the
    # session of the shell at its end. What ends the shell, or only looks at a line of its log that was written at
    # the start, must be the last.
    if [[ -n "${GESTO_HEADLESS_BRAVE:-}" ]]; then
        brave_tests
    else
        echo "NOT TESTED: the page of the browser over AT-SPI (GESTO_HEADLESS_BRAVE and GESTO_HEADLESS_AGENT are not set)"
    fi

    if [[ -n "${GESTO_HEADLESS_TESTBED:-}" ]]; then
        echo "== the testbed"
        testbed_tests
    else
        echo "NOT TESTED: focus, profile and stroke with the real daemon code (GESTO_HEADLESS_TESTBED is not set)"
    fi

    if [[ -n "${GESTO_HEADLESS_SHOW_LOG:-}" ]]; then
        echo "--- end of the shell log"
        tail -n 60 "$shell_log"
    fi
    check_shell_log
    check_no_file_index
    echo "OK: all headless tests passed"
}

case "${1:-}" in
    "") outer ;;
    --inside) inside ;;
    *) echo "usage: $0" >&2; exit 64 ;;
esac
