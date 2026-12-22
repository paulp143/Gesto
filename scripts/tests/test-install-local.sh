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
else
    # An install with --skip-build from a throw-away tree: the GNOME Shell extension comes along, without its tests.
    fake="$TEST_TMP/repo"
    mkdir -p "$fake/GestoLinux/scripts" "$fake/GestoLinux/.build/release" "$fake/GestoLinux/Resources/profiles"
    cp "$script" "$fake/GestoLinux/scripts/install-local.sh"
    cp /bin/true "$fake/GestoLinux/.build/release/gesto"
    echo '{}' > "$fake/GestoLinux/Resources/profiles/a.json"
    printf '#!/bin/sh\n' > "$fake/GestoLinux/Resources/setup-permissions.sh"
    echo notes > "$fake/ReleaseNotes.md"
    echo notes > "$fake/ReleaseNotes.en.md"
    cp -R "$scripts_dir/../GestoLinux/GnomeExtension" "$fake/GestoLinux/GnomeExtension"
    home="$TEST_TMP/home"
    mkdir -p "$home"
    prefix="$home/opt/gesto"
    sandbox=(env HOME="$home" XDG_DATA_HOME="$home/.local/share")
    install_local=(bash "$fake/GestoLinux/scripts/install-local.sh" --skip-build --prefix "$prefix")
    assert_exit 0 "${sandbox[@]}" "${install_local[@]}"
    shipped="$prefix/share/gesto/gnome-extension"
    # shellcheck source=../release/gnome-extension-files.sh
    source "$scripts_dir/release/gnome-extension-files.sh"
    for file in "${gnome_extension_files[@]}"; do
        if [ "$file" = metadata.json ]; then
            # A source install adds only its version-name line.
            assert_exit 0 cmp "$fake/GestoLinux/GnomeExtension/$file" <(grep -v '"version-name"' "$shipped/$file")
        else
            assert_exit 0 cmp "$fake/GestoLinux/GnomeExtension/$file" "$shipped/$file"
        fi
        assert_exit 0 test "$(stat -c '%a' "$shipped/$file")" = 644
    done
    # The version-name follows the content, so the daemon renews the user's copy after a change and only then.
    version_name() { sed -n 's/^ *"version-name": "\(.*\)",$/\1/p' "$shipped/metadata.json"; }
    first=$(version_name)
    assert_exit 0 grep -qxE 'dev\.[0-9a-f]{12}' <<<"$first"
    assert_exit 0 "${sandbox[@]}" "${install_local[@]}"
    assert_exit 0 test "$(version_name)" = "$first"
    echo '// changed' >> "$fake/GestoLinux/GnomeExtension/lib/reporter.js"
    assert_exit 0 "${sandbox[@]}" "${install_local[@]}"
    assert_exit 1 test "$(version_name)" = "$first"
    assert_exit 1 test -e "$shipped/tests"
    assert_exit 1 test -e "$home/.local/share/gnome-shell"
    # A file that is gone from the sources does not stay behind.
    echo stale > "$shipped/lib/stale.js"
    assert_exit 0 "${sandbox[@]}" "${install_local[@]}"
    assert_exit 1 test -e "$shipped/lib/stale.js"
fi
finish
