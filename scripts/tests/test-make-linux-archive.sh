#!/bin/bash
# Tests for scripts/release/make-linux-archive.sh (issue #209).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

make_archive="$scripts_dir/release/make-linux-archive.sh"
# shellcheck source=../release/gnome-extension-files.sh
source "$scripts_dir/release/gnome-extension-files.sh"

# Usage errors.
assert_exit 2 "$make_archive"
assert_exit 2 "$make_archive" --stage "$TEST_TMP/s" --version 1.0 --output "$TEST_TMP/o"
assert_exit 2 "$make_archive" --stage "$TEST_TMP/s" --version 01.0.0 --output "$TEST_TMP/o"
assert_exit 2 "$make_archive" --stage "$TEST_TMP/s" --version 1.0.0 --output "$TEST_TMP/o" --epoch abc
assert_exit 2 "$make_archive" --stage "$TEST_TMP/s" --version 1.0.0 --output "$TEST_TMP/o" --bogus

if [ "$(uname -s)" != "Linux" ]; then
    assert_exit 1 "$make_archive" --stage "$TEST_TMP/s" --version 1.0.0 --output "$TEST_TMP/o"
    assert_output_contains "needs Linux"
    finish
    exit 0
fi

# A staged install as build-linux.sh leaves it.
make_stage() {
    local dir=$1
    mkdir -p "$dir/bin" "$dir/share/gesto/profiles"
    for name in gesto gesto-agent gesto-settings gesto-update; do
        printf '#!/bin/sh\n' > "$dir/bin/$name"
        chmod 0755 "$dir/bin/$name"
    done
    echo '{}' > "$dir/share/gesto/profiles/a.json"
    printf '#!/bin/sh\n' > "$dir/share/gesto/setup-permissions.sh"
    chmod 0755 "$dir/share/gesto/setup-permissions.sh"
    echo "1.2.3" > "$dir/share/gesto/version"
    echo "key bytes" > "$dir/share/gesto/update-key.gpg"
    echo "0123456789ABCDEF0123456789ABCDEF01234567" > "$dir/share/gesto/update-key.fingerprint"
    printf '# Neuerungen in Gesto\n\n## 1.2.3\n' > "$dir/share/gesto/ReleaseNotes.md"
    printf "# What's New in Gesto\n\n## 1.2.3\n" > "$dir/share/gesto/ReleaseNotes.en.md"
    # The GNOME Shell extension, plus what must not get into the archive.
    local extension="$dir/share/gesto/gnome-extension"
    mkdir -p "$extension/lib/logic" "$extension/tests"
    for name in "${gnome_extension_files[@]}" tests/wire.test.js; do
        echo "// $name" > "$extension/$name"
    done
    printf '#!/bin/sh\n' > "$dir/bin/gesto-testbed"
    chmod 0755 "$dir/bin/gesto-testbed"
}
stage="$TEST_TMP/stage"
make_stage "$stage"

assert_exit 0 "$make_archive" --stage "$stage" --version 1.2.3 --output "$TEST_TMP/out1" --epoch 1700000000 --require-key
archive="$TEST_TMP/out1/gesto-1.2.3-linux-amd64.tar.gz"
assert_output_contains "$archive"
# A stage without the release notes is refused (issue #243).
no_notes="$TEST_TMP/stage-no-notes"
make_stage "$no_notes"
rm "$no_notes/share/gesto/ReleaseNotes.md"
assert_exit 1 "$make_archive" --stage "$no_notes" --version 1.2.3 --output "$TEST_TMP/out-no-notes" --epoch 1700000000
assert_output_contains "ReleaseNotes.md"
# A stage without the English release notes is refused too (issue #266).
no_english="$TEST_TMP/stage-no-english"
make_stage "$no_english"
rm "$no_english/share/gesto/ReleaseNotes.en.md"
assert_exit 1 "$make_archive" --stage "$no_english" --version 1.2.3 --output "$TEST_TMP/out-no-english" --epoch 1700000000
assert_output_contains "ReleaseNotes.en.md"

# Reproducible: the same input gives the same bytes, also from another directory and after touching the stage.
touch "$stage/bin/gesto"
assert_exit 0 "$make_archive" --stage "$stage" --version 1.2.3 --output "$TEST_TMP/out2" --epoch 1700000000 --require-key
assert_exit 0 cmp "$archive" "$TEST_TMP/out2/gesto-1.2.3-linux-amd64.tar.gz"
# A different epoch gives a different archive.
assert_exit 0 "$make_archive" --stage "$stage" --version 1.2.3 --output "$TEST_TMP/out3" --epoch 1700000001
assert_exit 1 cmp "$archive" "$TEST_TMP/out3/gesto-1.2.3-linux-amd64.tar.gz"

# Plain ustar: the magic sits at byte 257 of the first header.
gzip -dc "$archive" > "$TEST_TMP/plain.tar"
printf 'ustar\0' > "$TEST_TMP/magic"
head -c 263 "$TEST_TMP/plain.tar" | tail -c 6 > "$TEST_TMP/found"
assert_exit 0 cmp "$TEST_TMP/magic" "$TEST_TMP/found"

# No gzip timestamp or name: bytes 4 to 8 of the gzip header are zero.
head -c 8 "$archive" | tail -c 4 | od -An -tx1 > "$TEST_TMP/gzip-time"
assert_file_contains "$TEST_TMP/gzip-time" "00 00 00 00"

# Owner 0, numeric; names sorted; one top folder; the installer and the key are inside.
tar -tvf "$archive" > "$TEST_TMP/long-listing"
if grep -v -E ' 0/0 ' "$TEST_TMP/long-listing" | grep -q .; then
    echo "FAIL: an entry has an owner other than 0/0"
    failures=$((failures + 1))
else
    echo "ok: every entry is owned by 0/0"
fi
tar -tf "$archive" > "$TEST_TMP/listing"
LC_ALL=C sort "$TEST_TMP/listing" > "$TEST_TMP/listing-sorted"
assert_exit 0 cmp "$TEST_TMP/listing" "$TEST_TMP/listing-sorted"
if grep -v -E '^gesto-1\.2\.3(/|$)' "$TEST_TMP/listing" | grep -q .; then
    echo "FAIL: an entry is outside gesto-1.2.3"
    failures=$((failures + 1))
else
    echo "ok: everything is inside gesto-1.2.3"
fi
for entry in install-user.sh share/gesto/update-key.gpg share/gesto/update-key.fingerprint share/gesto/version bin/gesto-update; do
    assert_file_contains "$TEST_TMP/listing" "gesto-1.2.3/$entry"
done
assert_file_contains "$TEST_TMP/long-listing" "-rwxr-xr-x 0/0 "

# The GNOME Shell extension ships as plain files; its tests and the test program do not ship.
for file in "${gnome_extension_files[@]}"; do
    assert_exit 0 bash -c "grep ' gesto-1.2.3/share/gesto/gnome-extension/$file\$' '$TEST_TMP/long-listing' | grep -q -- '^-rw-r--r--'"
done
assert_file_lacks "$TEST_TMP/listing" "gnome-extension/tests"
assert_file_lacks "$TEST_TMP/listing" "gesto-testbed"
# The update helper refuses an "@" in a name (the extension's UUID has one) and symbolic links.
assert_file_lacks "$TEST_TMP/listing" "@"
assert_exit 1 bash -c "grep -q '^l' '$TEST_TMP/long-listing'"
# A stage without a file of the extension is refused.
no_extension="$TEST_TMP/stage-no-extension"
make_stage "$no_extension"
rm "$no_extension/share/gesto/gnome-extension/extension.js"
assert_exit 1 "$make_archive" --stage "$no_extension" --version 1.2.3 --output "$TEST_TMP/out-no-extension" --epoch 1700000000
assert_output_contains "gnome-extension/extension.js"

# Modes: scripts and binaries executable, other files not.
assert_exit 0 bash -c "grep ' gesto-1.2.3/share/gesto/version\$' '$TEST_TMP/long-listing' | grep -q -- '-rw-r--r--'"
assert_exit 0 bash -c "grep ' gesto-1.2.3/install-user.sh\$' '$TEST_TMP/long-listing' | grep -q -- '-rwxr-xr-x'"

# A release must carry the key.
rm "$stage/share/gesto/update-key.gpg"
assert_exit 1 "$make_archive" --stage "$stage" --version 1.2.3 --output "$TEST_TMP/out4" --require-key
assert_output_contains "update-key.gpg"
assert_exit 0 "$make_archive" --stage "$stage" --version 1.2.3 --output "$TEST_TMP/out4"
# The key without its fingerprint is no release either.
echo "key bytes" > "$stage/share/gesto/update-key.gpg"
rm "$stage/share/gesto/update-key.fingerprint"
assert_exit 1 "$make_archive" --stage "$stage" --version 1.2.3 --output "$TEST_TMP/out6" --require-key
assert_output_contains "update-key.fingerprint"
echo "0123456789ABCDEF0123456789ABCDEF01234567" > "$stage/share/gesto/update-key.fingerprint"

# The stage must hold the version that is built.
assert_exit 1 "$make_archive" --stage "$stage" --version 1.2.4 --output "$TEST_TMP/out5"
assert_output_contains "does not hold 1.2.4"

# A missing binary and a symbolic link in the stage fail.
rm "$stage/bin/gesto-update"
assert_exit 1 "$make_archive" --stage "$stage" --version 1.2.3 --output "$TEST_TMP/out6"
assert_output_contains "gesto-update"
stage_link="$TEST_TMP/stage-link"
make_stage "$stage_link"
ln -s gesto "$stage_link/bin/link"
assert_exit 1 "$make_archive" --stage "$stage_link" --version 1.2.3 --output "$TEST_TMP/out7"
assert_output_contains "symbolic link"

# Without GNU tar (a fake that says it is bsdtar) the script refuses.
fakebin="$TEST_TMP/fakebin"
mkdir -p "$fakebin"
cat > "$fakebin/tar" <<'FAKE'
#!/bin/sh
echo "bsdtar 3.7.2 - libarchive 3.7.2"
FAKE
chmod +x "$fakebin/tar"
assert_exit 1 env PATH="$fakebin:$PATH" bash "$make_archive" --stage "$stage_link" --version 1.2.3 --output "$TEST_TMP/out8"
assert_output_contains "GNU tar"
finish
