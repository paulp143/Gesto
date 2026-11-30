#!/bin/bash
# Tests for scripts/release/make-dmg.sh and scripts/release/checksum.sh (issue #130).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

make_dmg="$scripts_dir/release/make-dmg.sh"
checksum="$scripts_dir/release/checksum.sh"
sign="$scripts_dir/release/sign.sh"

# CI runners have no usable Finder, and flaky Finder runs would fail every push. There the layout
# is skipped; the release workflow does not set this (checked below) and builds the real layout.
# GESTO_DMG_SKIP_LAYOUT is cleared first so that a value from the caller's environment never
# decides what this test covers.
unset GESTO_DMG_SKIP_LAYOUT
layout_checked=1
if [ -n "${CI:-}" ]; then
    layout_checked=0
    export GESTO_DMG_SKIP_LAYOUT=1
fi
# Finder addresses the volume by name, so a Gesto volume that is already mounted blocks the build.
if hdiutil info | grep -q '/Volumes/Gesto'; then
    echo "FAIL: /Volumes/Gesto is mounted; eject it and run this test again"
    failures=$((failures + 1))
    finish
fi
# Short pauses for the retries of the failure cases below.
export GESTO_RETRY_DELAY=0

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
# The window layout is stored: .DS_Store has the window size, icon size, picture background and
# icon positions, and the background image on the volume is the committed one.
if [ "$layout_checked" = 1 ]; then
    if [ ! -f "$mnt/.DS_Store" ] || [ ! -f "$mnt/.background/background.png" ]; then
        echo "FAIL: the image has no window layout (.DS_Store) or no background image"
        failures=$((failures + 1))
    else
        if ! /usr/bin/python3 -I "$scripts_dir/release/check-dmg-layout.py" "$mnt/.DS_Store" Gesto.app >"$TEST_TMP/layout"; then
            echo "FAIL: the window layout in .DS_Store is wrong:"
            sed 's/^/    /' "$TEST_TMP/layout"
            failures=$((failures + 1))
        fi
        if ! cmp -s "$mnt/.background/background.png" "$scripts_dir/assets/dmg-background.png"; then
            echo "FAIL: the background image in the disk image is not scripts/assets/dmg-background.png"
            failures=$((failures + 1))
        fi
    fi
    if [ "$(stat -f %Sf "$mnt/.background")" != hidden ]; then
        echo "FAIL: .background is not hidden in the disk image"
        failures=$((failures + 1))
    fi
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
if hdiutil info | grep -q '/Volumes/Gesto'; then
    echo "FAIL: the image of the tampered app is still mounted"
    failures=$((failures + 1))
fi

# The committed background matches the window of the layout script: 660x400 points at 144 dpi.
bg="$scripts_dir/assets/dmg-background.png"
bg_info=$(sips -g pixelWidth -g pixelHeight -g dpiWidth "$bg" 2>/dev/null | tr -s ' ' | tr '\n' ' ')
if [[ "$bg_info" != *"pixelWidth: 1320"* || "$bg_info" != *"pixelHeight: 800"* || "$bg_info" != *"dpiWidth: 144"* ]]; then
    echo "FAIL: dmg-background.png is not 1320x800 pixels at 144 dpi: $bg_info"
    failures=$((failures + 1))
fi
assert_file_contains "$scripts_dir/release/dmg-layout.applescript" "{200, 120, 860, 520}"

# The release workflow must never skip the layout.
assert_file_lacks "$scripts_dir/../.github/workflows/release.yml" GESTO_DMG_SKIP_LAYOUT

# Finder failures fail the build and leave nothing mounted. The fake osascript needs no GUI.
shim="$TEST_TMP/shim"
mkdir -p "$shim"
printf '#!/bin/sh\nexit 1\n' > "$shim/osascript"
chmod +x "$shim/osascript"
assert_exit 1 env -u GESTO_DMG_SKIP_LAYOUT PATH="$shim:$PATH" "$make_dmg" --app "$app" --version 7.7.7 --output "$TEST_TMP/finder-fails"
assert_output_contains "applying the window layout through Finder failed"
if hdiutil info | grep -q '/Volumes/Gesto' || [ -e "$TEST_TMP/finder-fails/Gesto-7.7.7.dmg" ]; then
    echo "FAIL: a failed layout left a mounted volume or an image behind"
    failures=$((failures + 1))
fi

# A Finder that hangs is stopped by the time limit of one attempt (three attempts of one second).
printf '#!/bin/sh\nsleep 60\n' > "$shim/osascript"
started=$SECONDS
assert_exit 1 env -u GESTO_DMG_SKIP_LAYOUT PATH="$shim:$PATH" GESTO_DMG_LAYOUT_TIMEOUT=1 "$make_dmg" --app "$app" --version 7.7.8 --output "$TEST_TMP/finder-hangs"
if [ $((SECONDS - started)) -gt 40 ]; then
    echo "FAIL: a hanging Finder was not stopped by GESTO_DMG_LAYOUT_TIMEOUT"
    failures=$((failures + 1))
fi
if hdiutil info | grep -q '/Volumes/Gesto'; then
    echo "FAIL: a hanging Finder left a mounted volume behind"
    failures=$((failures + 1))
fi

# Usage errors.
assert_exit 2 "$make_dmg" --app /nonexistent/Gesto.app --version 1.0.0
assert_exit 2 "$make_dmg" --app "$app" --version 1.0
assert_exit 2 "$make_dmg" --app "$app"
assert_exit 2 env GESTO_RETRY_DELAY=x "$make_dmg" --app "$app" --version 1.0.0
assert_exit 2 "$checksum"
assert_exit 2 "$checksum" "$TEST_TMP/missing.dmg"

# Nothing from these tests stays mounted.
if hdiutil info | grep -q "$(basename "$TEST_TMP")"; then
    echo "FAIL: an image from this test is still mounted"
    failures=$((failures + 1))
fi

finish
