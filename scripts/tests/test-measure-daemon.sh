#!/bin/bash
# Tests for the daemon measurement script (issue #167). The measurement itself needs Linux and a
# running gesto; on macOS only the argument handling and the clean failure are checked.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

script="$scripts_dir/../GestoLinux/scripts/measure-daemon.sh"

assert_exit 0 bash "$script" --help
assert_output_contains "Targets:"
assert_exit 64 bash "$script"
assert_exit 64 bash "$script" abc
assert_exit 64 bash "$script" 0
if [ "$(uname -s)" != "Linux" ]; then
    assert_exit 1 bash "$script" 5
    assert_output_contains "needs Linux"
fi
finish
