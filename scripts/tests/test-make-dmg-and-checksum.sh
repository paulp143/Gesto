#!/bin/bash
# Tests for scripts/release/make-dmg.sh and scripts/release/checksum.sh (issue #130).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

make_dmg="$scripts_dir/release/make-dmg.sh"
checksum="$scripts_dir/release/checksum.sh"
sign="$scripts_dir/release/sign.sh"

# make-dmg.sh verifies the signature of the app inside the image, so the fake app is signed.
app=$(make_fake_app "$TEST_TMP" Gesto com.gesto.test)
"$sign" --identity - "$app" >/dev/null 2>&1

# Not "$TEST_TMP/out": lib.sh stores the output of assert_exit in that file.
out_dir="$TEST_TMP/dist"
assert_exit 0 "$make_dmg" --app "$app" --version 9.9.9 --output "$out_dir"
dmg="$out_dir/Gesto-9.9.9.dmg"
if [ ! -f "$dmg" ]; then
    echo "FAIL: $dmg was not created"
    failures=$((failures + 1))
fi

# The image holds the app and a link to /Applications.
mnt="$TEST_TMP/mnt"
mkdir -p "$mnt"
hdiutil attach "$dmg" -readonly -nobrowse -noautoopen -mountpoint "$mnt" >/dev/null 2>&1
if [ ! -d "$mnt/Gesto.app" ] || [ "$(readlink "$mnt/Applications")" != "/Applications" ]; then
    echo "FAIL: the image does not contain Gesto.app and a link to /Applications"
    failures=$((failures + 1))
fi
# The window layout is stored: .DS_Store and the hidden background image are on the volume.
if [ ! -f "$mnt/.DS_Store" ] || [ ! -f "$mnt/.background/background.png" ]; then
    echo "FAIL: the image has no window layout (.DS_Store) or no background image"
    failures=$((failures + 1))
fi
hdiutil detach "$mnt" -quiet >/dev/null 2>&1

# checksum.sh writes a file that shasum accepts.
assert_exit 0 "$checksum" "$dmg"
if [ ! -f "$dmg.sha256" ] || ! (cd "$out_dir" && shasum -a 256 -c Gesto-9.9.9.dmg.sha256 >/dev/null 2>&1); then
    echo "FAIL: the checksum file is missing or does not match"
    failures=$((failures + 1))
fi

# The checksum line is a SHA-256 (64 hex digits), two spaces and the file name.
if ! grep -E -q '^[0-9a-f]{64}  Gesto-9\.9\.9\.dmg$' "$dmg.sha256"; then
    echo "FAIL: the checksum line is not in 'shasum -a 256' format"
    failures=$((failures + 1))
fi

# A file name with spaces works too.
cp "$dmg" "$out_dir/My Image.dmg"
assert_exit 0 "$checksum" "$out_dir/My Image.dmg"
if ! (cd "$out_dir" && shasum -a 256 -c "My Image.dmg.sha256" >/dev/null 2>&1); then
    echo "FAIL: the checksum of a file name with spaces does not match"
    failures=$((failures + 1))
fi

# sign.sh signs a disk image (a copy, so that the checksum above stays valid).
cp "$dmg" "$TEST_TMP/Signed.dmg"
assert_exit 0 "$sign" --identity - "$TEST_TMP/Signed.dmg"
if ! codesign -dv "$TEST_TMP/Signed.dmg" 2>&1 | grep -q 'Signature=adhoc'; then
    echo "FAIL: the disk image is not signed"
    failures=$((failures + 1))
fi

# An app that was changed after signing fails the check inside the image, and the image is not left
# mounted.
tampered=$(make_fake_app "$TEST_TMP/tampered" Gesto com.gesto.test)
"$sign" --identity - "$tampered" >/dev/null 2>&1
printf 'x' >> "$tampered/Contents/MacOS/Gesto"
assert_exit 1 "$make_dmg" --app "$tampered" --version 8.8.8 --output "$TEST_TMP/tampered-dist"
if hdiutil info | grep -q "tampered-dist"; then
    echo "FAIL: the image of the tampered app is still mounted"
    failures=$((failures + 1))
fi

# Usage errors.
assert_exit 2 "$make_dmg" --app /nonexistent/Gesto.app --version 1.0.0
assert_exit 2 "$make_dmg" --app "$app" --version 1.0
assert_exit 2 "$make_dmg" --app "$app"
assert_exit 2 "$checksum"
assert_exit 2 "$checksum" "$TEST_TMP/missing.dmg"

# Nothing from these tests stays mounted.
if hdiutil info | grep -q "$(basename "$TEST_TMP")"; then
    echo "FAIL: an image from this test is still mounted"
    failures=$((failures + 1))
fi

finish
