#!/bin/bash
# Tests for the local install script (issue #172). The install itself needs Linux and a Swift
# toolchain; here only the argument handling and the clean failure on macOS are checked.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

script="$scripts_dir/../GestoLinux/scripts/install-local.sh"

assert_exit 0 bash "$script" --help
assert_output_contains "Never uses sudo"
assert_exit 64 bash "$script" --bogus
assert_exit 64 bash "$script" --prefix
assert_exit 64 bash "$script" --prefix relative/dir
if [ "$(uname -s)" != "Linux" ]; then
    assert_exit 1 bash "$script"
    assert_output_contains "needs Linux"
fi
finish
