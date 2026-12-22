#!/bin/bash
# Tests for GestoLinux/scripts/install-user.sh (issue #211). The install itself needs Linux; on other systems only
# the argument handling and the clean refusal are checked.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

script="$scripts_dir/../GestoLinux/scripts/install-user.sh"
local_script="$scripts_dir/../GestoLinux/scripts/install-local.sh"
# shellcheck source=../release/gnome-extension-files.sh
source "$scripts_dir/release/gnome-extension-files.sh"

assert_exit 0 bash "$script" --help
assert_output_contains "Never uses sudo"
assert_exit 64 bash "$script" --bogus
assert_exit 64 bash "$script" --prefix
assert_exit 64 bash "$script" --prefix relative/dir

if [ "$(uname -s)" != "Linux" ]; then
    assert_exit 1 bash "$script"
    assert_output_contains "needs Linux"
    finish
    exit 0
fi

# An unpacked release: the script sits next to bin/ and share/, as in the archive. The binaries are copies of
# /bin/true, so `ldd` finds every library.
release="$TEST_TMP/release/gesto-1.2.3"
mkdir -p "$release/bin" "$release/share/gesto/profiles"
for name in gesto gesto-agent gesto-settings gesto-update; do
    cp /bin/true "$release/bin/$name"
done
echo "1.2.3" > "$release/share/gesto/version"
echo "{}" > "$release/share/gesto/profiles/a.json"
mkdir -p "$release/share/gesto/gnome-extension/lib/logic"
for file in "${gnome_extension_files[@]}"; do
    echo "// $file" > "$release/share/gesto/gnome-extension/$file"
    chmod 0644 "$release/share/gesto/gnome-extension/$file"
done
printf '#!/bin/sh\n' > "$release/share/gesto/setup-permissions.sh"
chmod 0755 "$release/share/gesto/setup-permissions.sh"
cp "$script" "$release/install-user.sh"
installer="$release/install-user.sh"

home="$TEST_TMP/home"
mkdir -p "$home/.config" "$home/.local/share" "$TEST_TMP/run"
chmod 0700 "$TEST_TMP/run"
prefix="$home/opt/gesto"
sandbox=(env HOME="$home" XDG_DATA_HOME="$home/.local/share" XDG_CONFIG_HOME="$home/.config" XDG_RUNTIME_DIR="$TEST_TMP/run")
echo "keep" > "$home/.config/sentinel"

# A fresh install into a private prefix.
assert_exit 0 "${sandbox[@]}" bash "$installer" --prefix "$prefix"
assert_output_contains "sudo $prefix/share/gesto/setup-permissions.sh"
assert_output_contains "Beim Anmelden starten"
assert_exit 0 test -x "$prefix/bin/gesto-update"
assert_exit 0 test -f "$prefix/share/gesto/profiles/a.json"
assert_file_contains "$prefix/share/gesto/version" "1.2.3"
# The GNOME Shell extension is installed with Gesto but not switched on: nothing goes to the user's extension folder
# (the listing of the home folder below proves that).
for file in "${gnome_extension_files[@]}"; do
    assert_exit 0 test "$(stat -c '%a' "$prefix/share/gesto/gnome-extension/$file")" = 644
done
assert_exit 0 bash -c "ls -A '$home/opt' | grep -q '^\\.gesto-install-' && exit 1 || exit 0"

# The menu entry is the one install-local.sh prints.
bash "$local_script" --print-launcher "$prefix/bin/gesto-settings" > "$TEST_TMP/expected.desktop"
assert_exit 0 cmp "$TEST_TMP/expected.desktop" "$home/.local/share/applications/gesto-settings.desktop"
# The application menu entry "Gesto" starts the daemon (issue #252).
bash "$local_script" --print-daemon-launcher "$prefix/bin/gesto" > "$TEST_TMP/expected-daemon.desktop"
assert_exit 0 cmp "$TEST_TMP/expected-daemon.desktop" "$home/.local/share/applications/gesto.desktop"

# A second install replaces the first completely and leaves no copy of the old one behind.
# The old files sit in bin/ and share/, the only folders a Gesto install holds (a file next to them makes the
# target refused, see below).
echo "stale" > "$prefix/bin/stale-file"
echo "1.2.4" > "$release/share/gesto/version"
assert_exit 0 "${sandbox[@]}" bash "$installer" --prefix "$prefix"
assert_exit 1 test -e "$prefix/bin/stale-file"
assert_file_contains "$prefix/share/gesto/version" "1.2.4"
assert_exit 0 bash -c "ls -A '$home/opt' | grep -q '^\\.gesto-install-' && exit 1 || exit 0"
assert_file_contains "$home/.config/sentinel" "keep"

# Nothing else changed: the home folder holds the prefix, the menu entry and what was there before.
listing=$(cd "$home" && find . -mindepth 1 -not -path './opt/gesto*' | sort)
expected_listing=$(printf '%s\n' ./.config ./.config/sentinel ./.local ./.local/share ./.local/share/applications \
    ./.local/share/applications/gesto-settings.desktop ./.local/share/applications/gesto.desktop ./opt | sort)
if [ "$listing" != "$expected_listing" ]; then
    echo "FAIL: unexpected files in the home folder:"
    printf '%s\n' "$listing" | sed 's/^/    /'
    failures=$((failures + 1))
else
    echo "ok: only the prefix and the menu entry were written"
fi

# A running Gesto holds the instance lock: the install refuses and changes nothing.
echo "1.2.5" > "$release/share/gesto/version"
exec 8>"$TEST_TMP/run/gesto.lock"
flock -n 8
assert_exit 1 "${sandbox[@]}" bash "$installer" --prefix "$prefix"
assert_output_contains "pkill -x gesto"
assert_file_contains "$prefix/share/gesto/version" "1.2.4"
exec 8>&-
assert_exit 0 "${sandbox[@]}" bash "$installer" --prefix "$prefix"
assert_file_contains "$prefix/share/gesto/version" "1.2.5"

# The .deb is installed: refuse (a fake dpkg-query that reports it).
fakebin="$TEST_TMP/fakebin"
mkdir -p "$fakebin"
cat > "$fakebin/dpkg-query" <<'FAKE'
#!/bin/sh
printf 'install ok installed'
FAKE
chmod +x "$fakebin/dpkg-query"
assert_exit 1 "${sandbox[@]}" PATH="$fakebin:$PATH" bash "$installer" --prefix "$TEST_TMP/other"
assert_output_contains "sudo apt remove gesto"
assert_exit 1 test -e "$TEST_TMP/other"

# A missing library of the update helper: say what to install.
rm "$fakebin/dpkg-query"
cat > "$fakebin/ldd" <<'FAKE'
#!/bin/sh
echo "	libcurl.so.4 => not found"
FAKE
chmod +x "$fakebin/ldd"
assert_exit 1 "${sandbox[@]}" PATH="$fakebin:$PATH" bash "$installer" --prefix "$TEST_TMP/other"
assert_output_contains "sudo apt install libcurl4"
assert_exit 1 test -e "$TEST_TMP/other"

# A target that is not a folder of its own is never replaced: the update would take its other files along.
mkdir -p "$TEST_TMP/mixed/gesto"
echo "keep" > "$TEST_TMP/mixed/gesto/notes"
assert_exit 1 "${sandbox[@]}" bash "$installer" --prefix "$TEST_TMP/mixed/gesto"
assert_output_contains "wird nicht ersetzt"
assert_file_contains "$TEST_TMP/mixed/gesto/notes" "keep"
assert_exit 1 test -e "$TEST_TMP/mixed/gesto/bin"

# The name must be gesto, whatever else the folder holds.
assert_exit 1 "${sandbox[@]}" bash "$installer" --prefix "$TEST_TMP/notgesto"
assert_output_contains "muss \"gesto\" heißen"
assert_exit 1 test -e "$TEST_TMP/notgesto"

# A parent folder that others can write to is refused: a swap there could be redirected.
mkdir -p "$TEST_TMP/open"
chmod 0777 "$TEST_TMP/open"
assert_exit 1 "${sandbox[@]}" bash "$installer" --prefix "$TEST_TMP/open/gesto"
assert_output_contains "für andere beschreibbar"
assert_exit 1 test -e "$TEST_TMP/open/gesto"
chmod 0755 "$TEST_TMP/open"

# Run from somewhere that is not an unpacked release.
cp "$script" "$TEST_TMP/lonely.sh"
assert_exit 1 "${sandbox[@]}" bash "$TEST_TMP/lonely.sh" --prefix "$TEST_TMP/other"
assert_output_contains "unpacked release archive"
finish
