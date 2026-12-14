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
# The menu entry is printed without installing anything, on every platform.
assert_exit 0 bash "$script" --print-launcher /home/u/.local/opt/gesto/bin/gesto-settings
assert_output_contains 'Exec="/home/u/.local/opt/gesto/bin/gesto-settings"'
assert_output_contains "StartupWMClass=gesto-settings"
assert_output_contains "Name=Gesto Einstellungen"
# A path with a dollar sign: it gets two backslashes in the file (Desktop Entry quoting plus string escape).
dollar='$'
assert_exit 0 bash "$script" --print-launcher "/opt/a b${dollar}c/gesto-settings"
assert_output_contains "Exec=\"/opt/a b\\\\${dollar}c/gesto-settings\""
# The update helper is part of the install (it is built with the daemon's package).
assert_file_contains "$script" "install_binary \"\$package/.build/release/gesto-update\" gesto-update"
# A source build drops the version file and the update key of an earlier release install.
assert_file_contains "$script" "rm -f \"\$prefix/share/gesto/version\" \"\$prefix/share/gesto/update-key.gpg\""
assert_file_contains "$script" "install -m 0644 \"\$repo/ReleaseNotes.md\" \"\$prefix/share/gesto/ReleaseNotes.md\""
assert_file_contains "$script" "install -m 0644 \"\$repo/ReleaseNotes.en.md\" \"\$prefix/share/gesto/ReleaseNotes.en.md\""
# The application menu entry "Gesto" (issue #252): same quoting rules, Exec of the daemon.
assert_exit 0 bash "$script" --print-daemon-launcher /home/u/.local/opt/gesto/bin/gesto
assert_output_contains "Name=Gesto"
assert_output_contains 'Exec="/home/u/.local/opt/gesto/bin/gesto"'
assert_output_contains "StartupNotify=false"
assert_output_contains "Terminal=false"
assert_exit 64 bash "$script" --print-daemon-launcher
assert_exit 64 bash "$script" --print-daemon-launcher relative/gesto
assert_exit 64 bash "$script" --print-launcher
assert_exit 64 bash "$script" --print-launcher relative/gesto-settings
if [ "$(uname -s)" != "Linux" ]; then
    assert_exit 1 bash "$script"
    assert_output_contains "needs Linux"
fi
finish
