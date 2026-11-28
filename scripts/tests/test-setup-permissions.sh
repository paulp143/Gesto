#!/bin/bash
# Tests for the Linux permission setup script (issue #171). Never run as root: the script would
# install the udev rule on this machine.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

if [ "$(id -u)" -eq 0 ]; then
    echo "refusing to run as root: setup-permissions.sh would change this system"
    exit 1
fi
script="$scripts_dir/../GestoLinux/Resources/setup-permissions.sh"

assert_exit 0 bash "$script" --print-rule
if [ "$(grep -o 'TAG+="uaccess"' "$TEST_TMP/out" | wc -l | tr -d ' ')" = 2 ]; then
    echo "ok: the rule tags exactly two device kinds"
else
    echo "FAIL: expected TAG+=\"uaccess\" exactly twice"
    failures=$((failures + 1))
fi
assert_output_contains 'ENV{ID_INPUT_KEYBOARD}!="1"'
assert_output_contains 'ENV{ID_INPUT_MOUSE}=="1"'
assert_exit 64 bash "$script" --foo
assert_exit 64 bash "$script" --print-rule extra
assert_exit 77 bash "$script"
assert_output_contains "must run as root"
assert_exit 77 bash "$script" --uninstall
finish
