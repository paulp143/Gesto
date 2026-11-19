#!/bin/bash
# Tests for scripts/release/sign.sh and scripts/release/verify-signature.sh (issues #129, #130).
# shellcheck source=lib.sh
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

# import-certificate.sh and remove-keychain.sh. These cases must never create a keychain: every
# one of them fails before `security create-keychain`. The real import is checked with the real
# certificate in the dry run (docs/signing.md).
import="$scripts_dir/release/import-certificate.sh"
remove="$scripts_dir/release/remove-keychain.sh"
keychain="$TEST_TMP/k.keychain-db"

# No options.
assert_exit 2 "$import"

# The certificate and its password come from the environment.
assert_exit 2 env -u SIGNING_CERTIFICATE_P12_BASE64 -u SIGNING_CERTIFICATE_PASSWORD \
    "$import" --keychain "$keychain" --expected-sha1-file "$pin"
assert_output_contains "must be set"

# A relative keychain path could hit the keychains of the user.
assert_exit 2 env SIGNING_CERTIFICATE_P12_BASE64=ZHVtbXk= SIGNING_CERTIFICATE_PASSWORD=x \
    "$import" --keychain login.keychain-db --expected-sha1-file "$pin"
assert_output_contains "absolute"

# The pin file is missing or not a SHA-1.
assert_exit 3 env SIGNING_CERTIFICATE_P12_BASE64=ZHVtbXk= SIGNING_CERTIFICATE_PASSWORD=x \
    "$import" --keychain "$keychain" --expected-sha1-file "$TEST_TMP/missing.sha1"
assert_output_contains "docs/signing.md"
assert_exit 3 env SIGNING_CERTIFICATE_P12_BASE64=ZHVtbXk= SIGNING_CERTIFICATE_PASSWORD=x \
    "$import" --keychain "$keychain" --expected-sha1-file "$TEST_TMP/bad.sha1"

if [ -e "$keychain" ]; then
    echo "FAIL: import-certificate.sh created a keychain although a check failed"
    failures=$((failures + 1))
fi

# remove-keychain.sh is idempotent and only accepts absolute paths.
assert_exit 0 "$remove" --keychain "$TEST_TMP/none.keychain-db"
assert_exit 2 "$remove" --keychain login.keychain-db
assert_exit 2 "$remove"

# The scripts never print the secrets they handle.
if grep -n -E 'echo.*SIGNING_CERTIFICATE|printf.*SIGNING_CERTIFICATE_PASSWORD' "$import" | grep -v 'must be set' | grep -q .; then
    echo "FAIL: import-certificate.sh prints a secret"
    failures=$((failures + 1))
fi

finish
