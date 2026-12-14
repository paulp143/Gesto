#!/bin/bash
# Tests for scripts/release/build-linux.sh (issue #173).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

build_linux="$scripts_dir/release/build-linux.sh"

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
    cp "$build_linux" "$fake/scripts/release/build-linux.sh"
    for bin in "$fake/GestoLinux/.build/release/gesto" "$fake/GestoLinux/.build/release/gesto-update" \
        "$fake/GestoLinux/Desktop/.build/release/gesto-agent" "$fake/GestoLinux/Desktop/.build/release/gesto-settings"; do
        cp /bin/true "$bin"
    done
    echo '{}' > "$fake/GestoLinux/Resources/profiles/a.json"
    printf '#!/bin/sh\n' > "$fake/GestoLinux/Resources/setup-permissions.sh"
    printf '# Neuerungen in Gesto\n\n## 1.2.3\n' > "$fake/ReleaseNotes.md"
    printf "# What's New in Gesto\n\n## 1.2.3\n" > "$fake/ReleaseNotes.en.md"
    staged="$fake/scripts/release/build-linux.sh"

    assert_exit 0 bash "$staged" --skip-build --output "$TEST_TMP/stage-no-key" --version 1.2.3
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
