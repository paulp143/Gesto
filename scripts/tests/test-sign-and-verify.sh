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
assert_output_contains "ad-hoc signature"

# verify-signature.sh: wrong identifier.
assert_exit 1 "$verify" --identifier com.gesto.other --certificate-sha1-file "$pin" "$app"
assert_output_contains "Identifier"

# verify-signature.sh: usage error.
assert_exit 2 "$verify" "$app"

# verify-signature.sh: a signature without the hardened runtime is rejected.
no_runtime=$(make_fake_app "$TEST_TMP" NoRuntime com.gesto.test)
codesign --force --sign - "$no_runtime" >/dev/null 2>&1
assert_exit 1 "$verify" --identifier com.gesto.test --certificate-sha1-file "$pin" "$no_runtime"
assert_output_contains "hardened runtime"

# verify-signature.sh: an app that was changed after signing is rejected.
broken=$(make_fake_app "$TEST_TMP" Broken com.gesto.test)
"$sign" --identity - "$broken" >/dev/null 2>&1
printf 'x' >> "$broken/Contents/MacOS/Broken"
assert_exit 1 "$verify" --identifier com.gesto.test --certificate-sha1-file "$pin" "$broken"
assert_output_contains "does not verify"

# verify-signature.sh with explicit designated requirements that an ad-hoc signature can satisfy.
# They reach the branches that a certificate-signed app reaches (identifier, pinned hash, success).
# A real certificate is covered by the dry run of the release workflow (docs/signing.md).
sign_with_requirement() {
    codesign --force --sign - --options runtime --requirements "=designated => $2" "$1" >/dev/null 2>&1
}
pin_hash="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
printf '%s\n' "$(printf '%s' "$pin_hash" | tr '[:lower:]' '[:upper:]')" > "$TEST_TMP/pin-upper.sha1"

# The requirement names the identifier but not the pinned certificate.
only_id=$(make_fake_app "$TEST_TMP" OnlyId com.gesto.test)
sign_with_requirement "$only_id" 'identifier "com.gesto.test"'
assert_exit 1 "$verify" --identifier com.gesto.test --certificate-sha1-file "$pin" "$only_id"
assert_output_contains "pinned certificate"

# The requirement does not name the identifier at all.
no_id=$(make_fake_app "$TEST_TMP" NoId com.gesto.test)
sign_with_requirement "$no_id" 'true'
assert_exit 1 "$verify" --identifier com.gesto.test --certificate-sha1-file "$pin" "$no_id"
assert_output_contains "does not name"

# The requirement names the pinned certificate but not the identifier: only the identifier check
# can reject it, so it must not be skipped.
pin_only=$(make_fake_app "$TEST_TMP" PinOnly com.gesto.test)
sign_with_requirement "$pin_only" "certificate root = H\"$pin_hash\" or true"
assert_exit 1 "$verify" --identifier com.gesto.test --certificate-sha1-file "$pin" "$pin_only"
assert_output_contains "does not name"

# The requirement names another certificate than the pinned one.
wrong_pin=$(make_fake_app "$TEST_TMP" WrongPin com.gesto.test)
sign_with_requirement "$wrong_pin" 'identifier "com.gesto.test" and (certificate root = H"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb" or true)'
assert_exit 1 "$verify" --identifier com.gesto.test --certificate-sha1-file "$pin" "$wrong_pin"
assert_output_contains "pinned certificate"

# The requirement names the identifier and the pinned certificate: success, also when the pin file
# is written in upper case.
good=$(make_fake_app "$TEST_TMP" Good com.gesto.test)
sign_with_requirement "$good" "identifier \"com.gesto.test\" and (certificate root = H\"$pin_hash\" or true)"
assert_exit 0 "$verify" --identifier com.gesto.test --certificate-sha1-file "$pin" "$good"
assert_output_contains "designated =>"
assert_exit 0 "$verify" --identifier com.gesto.test --certificate-sha1-file "$TEST_TMP/pin-upper.sha1" "$good"

# import-certificate.sh and remove-keychain.sh. These cases must never create a keychain: every
# one of them fails before `security create-keychain`. The real import is checked with the real
# certificate in the dry run (docs/signing.md).
import="$scripts_dir/release/import-certificate.sh"
remove="$scripts_dir/release/remove-keychain.sh"
keychain="$TEST_TMP/gesto-test.keychain-db"

# No options.
assert_exit 2 "$import"

# The certificate and its password come from the environment.
assert_exit 2 env -u SIGNING_CERTIFICATE_P12_BASE64 -u SIGNING_CERTIFICATE_PASSWORD \
    "$import" --keychain "$keychain" --expected-sha1-file "$pin"
assert_output_contains "must be set"

# A relative keychain path is refused. The name is harmless on purpose, see the note below.
assert_exit 2 env SIGNING_CERTIFICATE_P12_BASE64=ZHVtbXk= SIGNING_CERTIFICATE_PASSWORD=x \
    "$import" --keychain gesto-relative-test.keychain-db --expected-sha1-file "$pin"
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
assert_exit 0 "$remove" --keychain "$TEST_TMP/gesto-none.keychain-db"
assert_exit 2 "$remove" --keychain gesto-relative-test.keychain-db
assert_exit 2 "$remove"

# Only a dedicated keychain may be created or deleted. IMPORTANT: these probes must only ever use
# harmless paths under $TEST_TMP. Never use the name of a real keychain (such as the login keychain)
# here: a regression in the guard, or a mutated copy of the script, would then act on it for real.
for bad in "$TEST_TMP/login.keychain-db" "$TEST_TMP/gesto-test.keychain" \
    "$TEST_TMP/Library/Keychains/gesto-test.keychain-db" "$TEST_TMP/../gesto-test.keychain-db"; do
    assert_exit 2 env SIGNING_CERTIFICATE_P12_BASE64=ZHVtbXk= SIGNING_CERTIFICATE_PASSWORD=x \
        "$import" --keychain "$bad" --expected-sha1-file "$pin"
    assert_exit 2 "$remove" --keychain "$bad"
done

# The scripts never print the secrets they handle.
if grep -n -E 'echo.*SIGNING_CERTIFICATE|printf.*SIGNING_CERTIFICATE_PASSWORD' "$import" | grep -v 'must be set' | grep -q .; then
    echo "FAIL: import-certificate.sh prints a secret"
    failures=$((failures + 1))
fi

finish
