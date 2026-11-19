#!/bin/bash
# Tests for scripts/release/sign.sh and scripts/release/verify-signature.sh (issues #129, #130).
source "$(dirname "$0")/lib.sh"

sign="$scripts_dir/release/sign.sh"
verify="$scripts_dir/release/verify-signature.sh"

# sign.sh: ad-hoc identity "-" signs with the hardened runtime.
app=$(make_fake_app "$TEST_TMP" Signed com.gesto.test)
assert_exit 0 "$sign" --identity - "$app"
codesign -dv "$app" > "$TEST_TMP/info" 2>&1
if ! grep -q 'runtime' "$TEST_TMP/info"; then
    echo "FAIL: signed app has no hardened runtime flag"
    failures=$((failures + 1))
fi

# sign.sh: nested code is not supported, so it is not signed silently.
nested=$(make_fake_app "$TEST_TMP" Nested com.gesto.test)
mkdir -p "$nested/Contents/Frameworks"
assert_exit 1 "$sign" --identity - "$nested"
assert_output_contains "nested code"

# sign.sh: usage errors.
assert_exit 2 "$sign" "$app"
assert_exit 2 "$sign" --identity -
assert_exit 2 "$sign" --identity - "$TEST_TMP/missing.app"
assert_exit 2 "$sign" --identity - "$TEST_TMP/info"

# verify-signature.sh: a pin file that is not a SHA-1 is an environment problem.
printf '%s\n' "not-a-hash" > "$TEST_TMP/bad.sha1"
assert_exit 3 "$verify" --identifier com.gesto.test --certificate-sha1-file "$TEST_TMP/bad.sha1" "$app"
assert_exit 3 "$verify" --identifier com.gesto.test --certificate-sha1-file "$TEST_TMP/missing.sha1" "$app"
assert_output_contains "docs/signing.md"

# verify-signature.sh: an ad-hoc signature has a cdhash requirement, not the pinned certificate.
pin="$TEST_TMP/pin.sha1"
printf '%s\n' "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" > "$pin"
assert_exit 1 "$verify" --identifier com.gesto.test --certificate-sha1-file "$pin" "$app"
assert_output_contains "cdhash"

# verify-signature.sh: wrong identifier.
assert_exit 1 "$verify" --identifier com.gesto.other --certificate-sha1-file "$pin" "$app"
assert_output_contains "Identifier"

# verify-signature.sh: usage error.
assert_exit 2 "$verify" "$app"

finish
