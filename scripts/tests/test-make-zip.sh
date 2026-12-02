#!/bin/bash
# Tests for scripts/release/make-zip.sh and scripts/release/verify-zip.sh (issue #191).
# Signing uses ad-hoc signatures with explicit requirements only; no test touches a keychain.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

make_zip="$scripts_dir/release/make-zip.sh"
verify_zip="$scripts_dir/release/verify-zip.sh"

# An ad-hoc signature with an explicit designated requirement (see test-sign-and-verify.sh).
sign_with_requirement() {
    codesign --force --sign - --options runtime --requirements "=designated => $2" "$1" >/dev/null 2>&1
}
pin_hash="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
pin="$TEST_TMP/pin.sha1"
printf '%s\n' "$pin_hash" > "$pin"
good_requirement="identifier \"com.gesto.test\" and (certificate root = H\"$pin_hash\" or true)"

# new_app <dir>: a fake Gesto.app in <dir>, signed so that verify-signature.sh accepts it.
new_app() {
    mkdir -p "$1"
    local app
    app=$(make_fake_app "$1" Gesto com.gesto.test)
    sign_with_requirement "$app" "$good_requirement"
    echo "$app"
}

# --- make-zip.sh ---
assert_exit 2 "$make_zip"
assert_output_contains "usage"
ok_app=$(new_app "$TEST_TMP/ok")
assert_exit 2 "$make_zip" --app "$ok_app" --version 1.2
assert_output_contains "not X.Y.Z"
assert_exit 2 "$make_zip" --version 1.2.3
assert_exit 2 "$make_zip" --app "$TEST_TMP/ok/Missing.app" --version 1.2.3
other_app=$(make_fake_app "$TEST_TMP" Other com.gesto.test)
assert_exit 2 "$make_zip" --app "$other_app" --version 1.2.3
assert_output_contains "Gesto.app"

assert_exit 0 "$make_zip" --app "$ok_app" --version 1.2.3 --output "$TEST_TMP/zip-out"
zip="$TEST_TMP/zip-out/Gesto-1.2.3.zip"
if [ ! -f "$zip" ]; then
    echo "FAIL: $zip was not written"
    failures=$((failures + 1))
fi
assert_output_contains "$zip"
if ! unzip -l "$zip" | grep -q 'Gesto.app/Contents/MacOS/Gesto'; then
    echo "FAIL: the archive does not contain Gesto.app/Contents/MacOS/Gesto"
    failures=$((failures + 1))
fi

# --- verify-zip.sh ---
assert_exit 2 "$verify_zip"
assert_exit 2 "$verify_zip" --identifier com.gesto.test "$zip"
assert_exit 2 "$verify_zip" --identifier com.gesto.test --certificate-sha1-file "$pin" "$TEST_TMP/missing.zip"

# A correctly signed archive passes. TMPDIR points to a private folder so that leftovers are visible.
mkdir -p "$TEST_TMP/tmpdir"
assert_exit 0 env TMPDIR="$TEST_TMP/tmpdir" "$verify_zip" --identifier com.gesto.test --certificate-sha1-file "$pin" "$zip"
assert_output_contains "designated =>"
if [ -n "$(ls -A "$TEST_TMP/tmpdir")" ]; then
    echo "FAIL: verify-zip.sh left a temporary folder behind"
    failures=$((failures + 1))
fi

# An archive larger than the app accepts is refused before it is unpacked.
assert_exit 1 "$verify_zip" --identifier com.gesto.test --certificate-sha1-file "$pin" --max-bytes 10 "$zip"
assert_output_contains "at most 10"
assert_exit 2 "$verify_zip" --identifier com.gesto.test --certificate-sha1-file "$pin" --max-bytes ten "$zip"

# The default limit is the one the app uses (ReleaseFeed.maximumInstallArchiveBytes).
swift_cap=$(grep -o 'maximumInstallArchiveBytes = [0-9_]*' "$scripts_dir/../GestoCore/Sources/GestoCore/ReleaseFeed.swift" \
    | grep -o '[0-9_]*$' | tr -d '_')
script_cap=$(grep -o '^max_bytes=[0-9]*' "$verify_zip" | cut -d= -f2)
if [ -z "$swift_cap" ] || [ "$swift_cap" != "$script_cap" ]; then
    echo "FAIL: verify-zip.sh allows ${script_cap:-?} bytes, the app ${swift_cap:-?}"
    failures=$((failures + 1))
else
    echo "ok: verify-zip.sh and the app agree on $swift_cap bytes"
fi

# A plain ad-hoc signature has a cdhash requirement.
mkdir -p "$TEST_TMP/adhoc"
adhoc=$(make_fake_app "$TEST_TMP/adhoc" Gesto com.gesto.test)
codesign --force --sign - --options runtime "$adhoc" >/dev/null 2>&1
"$make_zip" --app "$adhoc" --version 1.2.3 --output "$TEST_TMP/adhoc-out" >/dev/null
assert_exit 1 "$verify_zip" --identifier com.gesto.test --certificate-sha1-file "$pin" "$TEST_TMP/adhoc-out/Gesto-1.2.3.zip"
assert_output_contains "ad-hoc signature"

# A byte appended to the executable after signing breaks the signature.
tampered=$(new_app "$TEST_TMP/tampered")
printf 'x' >> "$tampered/Contents/MacOS/Gesto"
"$make_zip" --app "$tampered" --version 1.2.3 --output "$TEST_TMP/tampered-out" >/dev/null
assert_exit 1 "$verify_zip" --identifier com.gesto.test --certificate-sha1-file "$pin" "$TEST_TMP/tampered-out/Gesto-1.2.3.zip"
assert_output_contains "does not verify"

# Two apps in one archive.
mkdir -p "$TEST_TMP/two"
new_app "$TEST_TMP/two" >/dev/null
make_fake_app "$TEST_TMP/two" Other com.gesto.test >/dev/null
ditto -c -k "$TEST_TMP/two" "$TEST_TMP/two.zip"
assert_exit 1 "$verify_zip" --identifier com.gesto.test --certificate-sha1-file "$pin" "$TEST_TMP/two.zip"
assert_output_contains "exactly Gesto.app"

# Another app name only.
mkdir -p "$TEST_TMP/renamed"
make_fake_app "$TEST_TMP/renamed" Other com.gesto.test >/dev/null
ditto -c -k "$TEST_TMP/renamed" "$TEST_TMP/renamed.zip"
assert_exit 1 "$verify_zip" --identifier com.gesto.test --certificate-sha1-file "$pin" "$TEST_TMP/renamed.zip"
assert_output_contains "exactly Gesto.app"

# A symbolic link inside the app is refused, even before the signature is looked at.
linked=$(new_app "$TEST_TMP/linked")
mkdir -p "$linked/Contents/Resources"
ln -s /etc "$linked/Contents/Resources/escape"
"$make_zip" --app "$linked" --version 1.2.3 --output "$TEST_TMP/linked-out" >/dev/null
assert_exit 1 "$verify_zip" --identifier com.gesto.test --certificate-sha1-file "$pin" "$TEST_TMP/linked-out/Gesto-1.2.3.zip"
assert_output_contains "symbolic link"

# A file that is not a zip archive.
printf 'not a zip' > "$TEST_TMP/garbage.zip"
assert_exit 1 "$verify_zip" --identifier com.gesto.test --certificate-sha1-file "$pin" "$TEST_TMP/garbage.zip"
assert_output_contains "cannot extract"

finish
