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
hdiutil detach "$mnt" -quiet >/dev/null 2>&1

# checksum.sh writes a file that shasum accepts.
assert_exit 0 "$checksum" "$dmg"
if [ ! -f "$dmg.sha256" ] || ! (cd "$out_dir" && shasum -a 256 -c Gesto-9.9.9.dmg.sha256 >/dev/null 2>&1); then
    echo "FAIL: the checksum file is missing or does not match"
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
