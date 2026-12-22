#!/bin/bash
# Tests for scripts/release/build-linux.sh (issue #173).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

build_linux="$scripts_dir/release/build-linux.sh"

# The list of the extension's files that every package requires is the list of its sources without the tests.
# shellcheck source=../release/gnome-extension-files.sh
source "$scripts_dir/release/gnome-extension-files.sh"
listed=$(printf '%s\n' "${gnome_extension_files[@]}" | LC_ALL=C sort)
present=$(cd "$scripts_dir/../GestoLinux/GnomeExtension" && find . -type f ! -path './tests/*' | sed 's|^\./||' | LC_ALL=C sort)
assert_exit 0 test "$listed" = "$present"

# Usage errors.
assert_exit 2 "$build_linux"
assert_exit 2 "$build_linux" --output
assert_exit 2 "$build_linux" --bogus
assert_exit 2 "$build_linux" --output "$TEST_TMP/stage" --version
assert_exit 2 "$build_linux" --output "$TEST_TMP/stage" --version 1.0
assert_exit 2 "$build_linux" --output "$TEST_TMP/stage" --version 01.0.0

# ldd verification rejects any Swift/Foundation/Dispatch runtime library or missing ("not found") library.
bad_ldd="$TEST_TMP/bad_ldd.txt"
cat > "$bad_ldd" <<'EOF'
	linux-vdso.so.1 (0x00007fff12345000)
	libgtk-4.so.1 => /lib/x86_64-linux-gnu/libgtk-4.so.1 (0x00007f0000001000)
	libswiftCore.so => /usr/lib/swift/linux/libswiftCore.so (0x00007f0000002000)
EOF
assert_exit 1 bash -c "\"$build_linux\" --check-ldd < \"$bad_ldd\""
assert_output_contains "libswiftCore.so"

foundation_ldd="$TEST_TMP/foundation_ldd.txt"
cat > "$foundation_ldd" <<'EOF'
	libFoundationEssentials.so => /opt/custom/lib/libFoundationEssentials.so (0x00007f0000003000)
EOF
assert_exit 1 bash -c "\"$build_linux\" --check-ldd < \"$foundation_ldd\""
assert_output_contains "libFoundationEssentials.so"

missing_ldd="$TEST_TMP/missing_ldd.txt"
cat > "$missing_ldd" <<'EOF'
	libxcb.so.1 => not found
EOF
assert_exit 1 bash -c "\"$build_linux\" --check-ldd < \"$missing_ldd\""
assert_output_contains "not found"

good_ldd="$TEST_TMP/good_ldd.txt"
cat > "$good_ldd" <<'EOF'
	linux-vdso.so.1 (0x00007fff12345000)
	libgtk-4.so.1 => /lib/x86_64-linux-gnu/libgtk-4.so.1 (0x00007f0000001000)
	libxcb.so.1 => /lib/x86_64-linux-gnu/libxcb.so.1 (0x00007f0000002000)
	libX11.so.6 => /lib/x86_64-linux-gnu/libX11.so.6 (0x00007f0000003000)
	libc.so.6 => /lib/x86_64-linux-gnu/libc.so.6 (0x00007f0000004000)
EOF
assert_exit 0 bash -c "\"$build_linux\" --check-ldd < \"$good_ldd\""

# Only gesto-update may link libcurl: the check fails on a libcurl line and passes without one.
curl_ldd="$TEST_TMP/curl_ldd.txt"
cat > "$curl_ldd" <<'LDD'
	linux-vdso.so.1 (0x00007fff12345000)
	libcurl.so.4 => /lib/x86_64-linux-gnu/libcurl.so.4 (0x00007f0000005000)
LDD
assert_exit 1 bash -c "\"$build_linux\" --check-no-curl < \"$curl_ldd\""
assert_output_contains "libcurl.so.4"
assert_exit 0 bash -c "\"$build_linux\" --check-no-curl < \"$good_ldd\""
# libcurl is a system library: the Swift runtime check does not object to it.
assert_exit 0 bash -c "\"$build_linux\" --check-ldd < \"$curl_ldd\""

if [ "$(uname -s)" != "Linux" ]; then
    assert_exit 1 "$build_linux" --output "$TEST_TMP/stage"
    assert_output_contains "Linux"
else
    # Staging with --skip-build in a throw-away tree: the update key (issue #209) is staged only if the repo has it.
    fake="$TEST_TMP/repo"
    mkdir -p "$fake/scripts/release" "$fake/GestoLinux/Resources/profiles" "$fake/GestoLinux/.build/release" "$fake/GestoLinux/Desktop/.build/release"
    cp "$build_linux" "$scripts_dir/release/gnome-extension-files.sh" "$fake/scripts/release/"
    for bin in "$fake/GestoLinux/.build/release/gesto" "$fake/GestoLinux/.build/release/gesto-update" \
        "$fake/GestoLinux/Desktop/.build/release/gesto-agent" "$fake/GestoLinux/Desktop/.build/release/gesto-settings"; do
        cp /bin/true "$bin"
    done
    echo '{}' > "$fake/GestoLinux/Resources/profiles/a.json"
    printf '#!/bin/sh\n' > "$fake/GestoLinux/Resources/setup-permissions.sh"
    printf '# Neuerungen in Gesto\n\n## 1.2.3\n' > "$fake/ReleaseNotes.md"
    printf "# What's New in Gesto\n\n## 1.2.3\n" > "$fake/ReleaseNotes.en.md"
    staged="$fake/scripts/release/build-linux.sh"
    # The GNOME Shell extension with what must not ship: its tests, and the test program next to the binaries.
    extension="$fake/GestoLinux/GnomeExtension"
    mkdir -p "$extension/lib/logic" "$extension/tests/headless"
    printf '{\n    "uuid": "gesto@paulp143.github.io",\n    "shell-version": ["46"]\n}\n' > "$extension/metadata.json"
    for file in "${gnome_extension_files[@]:1}" tests/wire.test.js tests/headless/run.sh; do
        echo "// $file" > "$extension/$file"
    done
    chmod 0755 "$extension/tests/headless/run.sh"
    cp /bin/true "$fake/GestoLinux/.build/release/gesto-testbed"

    assert_exit 0 bash "$staged" --skip-build --output "$TEST_TMP/stage-no-key" --version 1.2.3
    shipped="$TEST_TMP/stage-no-key/share/gesto/gnome-extension"
    for file in "${gnome_extension_files[@]}"; do
        assert_exit 0 test "$(stat -c '%a' "$shipped/$file")" = 644
    done
    assert_exit 0 cmp "$extension/lib/logic/wire.js" "$shipped/lib/logic/wire.js"
    assert_exit 1 test -e "$shipped/tests"
    assert_exit 1 test -e "$TEST_TMP/stage-no-key/bin/gesto-testbed"
    assert_file_contains "$shipped/metadata.json" '"version-name": "1.2.3",'
    assert_file_contains "$shipped/metadata.json" '"uuid": "gesto@paulp143.github.io",'
    # A staged build without a version names none.
    assert_exit 0 bash "$staged" --skip-build --output "$TEST_TMP/stage-unversioned"
    assert_exit 0 cmp "$extension/metadata.json" "$TEST_TMP/stage-unversioned/share/gesto/gnome-extension/metadata.json"
    # Without the extension, or with a metadata.json the version cannot be written into, nothing is staged as good.
    mv "$extension/extension.js" "$TEST_TMP/extension.js"
    assert_exit 1 bash "$staged" --skip-build --output "$TEST_TMP/stage-no-extension" --version 1.2.3
    assert_output_contains "extension.js"
    mv "$TEST_TMP/extension.js" "$extension/extension.js"
    cp "$extension/metadata.json" "$TEST_TMP/metadata.json"
    echo '{"uuid": "gesto@paulp143.github.io"}' > "$extension/metadata.json"
    assert_exit 1 bash "$staged" --skip-build --output "$TEST_TMP/stage-one-line" --version 1.2.3
    assert_output_contains "metadata.json"
    mv "$TEST_TMP/metadata.json" "$extension/metadata.json"
    assert_exit 0 test -f "$TEST_TMP/stage-no-key/share/gesto/version"
    assert_exit 0 cmp "$fake/ReleaseNotes.md" "$TEST_TMP/stage-no-key/share/gesto/ReleaseNotes.md"
    assert_exit 0 cmp "$fake/ReleaseNotes.en.md" "$TEST_TMP/stage-no-key/share/gesto/ReleaseNotes.en.md"
    rm "$fake/ReleaseNotes.md"
    assert_exit 1 bash "$staged" --skip-build --output "$TEST_TMP/stage-no-notes" --version 1.2.3
    printf '# Neuerungen in Gesto\n\n## 1.2.3\n' > "$fake/ReleaseNotes.md"
    rm "$fake/ReleaseNotes.en.md"
    assert_exit 1 bash "$staged" --skip-build --output "$TEST_TMP/stage-no-english-notes" --version 1.2.3
    assert_output_contains "ReleaseNotes.en.md"
    printf "# What's New in Gesto\n\n## 1.2.3\n" > "$fake/ReleaseNotes.en.md"
    assert_exit 1 test -e "$TEST_TMP/stage-no-key/share/gesto/update-key.gpg"

    printf 'not a real key, only bytes\n' > "$fake/GestoLinux/Resources/update-key.gpg"
    printf '0123456789ABCDEF0123456789ABCDEF01234567\n' > "$fake/scripts/release/linux-signing-key.fingerprint"
    assert_exit 0 bash "$staged" --skip-build --output "$TEST_TMP/stage-key" --version 1.2.3
    assert_exit 0 test -f "$TEST_TMP/stage-key/share/gesto/update-key.gpg"
    assert_exit 0 cmp "$fake/GestoLinux/Resources/update-key.gpg" "$TEST_TMP/stage-key/share/gesto/update-key.gpg"
    assert_exit 0 cmp "$fake/scripts/release/linux-signing-key.fingerprint" "$TEST_TMP/stage-key/share/gesto/update-key.fingerprint"
    mode=$(stat -c '%a' "$TEST_TMP/stage-key/share/gesto/update-key.gpg")
    assert_exit 0 test "$mode" = 644

    # Staging again into the same folder without the key leaves no key of the earlier run behind.
    rm "$fake/GestoLinux/Resources/update-key.gpg"
    assert_exit 0 bash "$staged" --skip-build --output "$TEST_TMP/stage-key" --version 1.2.3
    assert_exit 1 test -e "$TEST_TMP/stage-key/share/gesto/update-key.gpg"
    # The pin is staged from its own repo file; the archive step insists on the pair with --require-key.
    assert_exit 0 test -f "$TEST_TMP/stage-key/share/gesto/update-key.fingerprint"
    rm "$fake/scripts/release/linux-signing-key.fingerprint"
    assert_exit 0 bash "$staged" --skip-build --output "$TEST_TMP/stage-key" --version 1.2.3
    assert_exit 1 test -e "$TEST_TMP/stage-key/share/gesto/update-key.fingerprint"
fi

finish
