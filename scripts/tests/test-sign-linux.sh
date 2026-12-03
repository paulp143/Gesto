#!/bin/bash
# Tests for scripts/release/sign-linux.sh and verify-linux-signature.sh (issue #209). The signing tests need gpg and a
# throw-away key in a temporary --homedir; the real ~/.gnupg is never touched.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

sign="$scripts_dir/release/sign-linux.sh"
verify="$scripts_dir/release/verify-linux-signature.sh"

# Usage errors.
assert_exit 2 "$sign"
assert_exit 2 "$sign" --archive "$TEST_TMP/a"
assert_exit 2 "$sign" --bogus
assert_exit 2 "$verify"
assert_exit 2 "$verify" --archive a --signature b --keyring c
assert_exit 2 "$verify" --bogus

archive="$TEST_TMP/gesto-1.2.3-linux-amd64.tar.gz"
printf 'archive bytes' > "$archive"
printf 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA\n' > "$TEST_TMP/fingerprint"

# Without the secrets: exit 2, whatever else is there.
assert_exit 2 env -u LINUX_SIGNING_KEY -u LINUX_SIGNING_KEY_PASSPHRASE "$sign" --archive "$archive" --fingerprint-file "$TEST_TMP/fingerprint"
assert_exit 2 env -u LINUX_SIGNING_KEY_PASSPHRASE LINUX_SIGNING_KEY=x "$sign" --archive "$archive" --fingerprint-file "$TEST_TMP/fingerprint"

# Without gpg (an empty PATH): exit 1, for signing and for verifying.
empty="$TEST_TMP/empty"
mkdir -p "$empty"
assert_exit 1 env PATH="$empty" LINUX_SIGNING_KEY=x LINUX_SIGNING_KEY_PASSPHRASE=y /bin/bash "$sign" --archive "$archive" --fingerprint-file "$TEST_TMP/fingerprint"
assert_output_contains "gpg is required"
assert_exit 1 env PATH="$empty" /bin/bash "$verify" --archive "$archive" --signature "$archive" --keyring "$archive" --fingerprint-file "$TEST_TMP/fingerprint"
assert_output_contains "gpgv is required"

if ! command -v gpg >/dev/null 2>&1 || ! command -v gpgv >/dev/null 2>&1; then
    echo "skipped: gpg is not installed, the signing tests need it"
    finish
    exit 0
fi

# A throw-away key with a passphrase, in its own home folder.
keyhome="$TEST_TMP/keyhome"
mkdir -m 0700 "$keyhome"
passphrase="test passphrase"
gpg --homedir "$keyhome" --batch --pinentry-mode loopback --passphrase "$passphrase" \
    --quick-gen-key test@example.invalid ed25519 sign never >/dev/null 2>&1
fingerprint=$(gpg --homedir "$keyhome" --with-colons --fingerprint 2>/dev/null | awk -F: '/^fpr/ { print $10; exit }')
printf '%s\n' "$fingerprint" > "$TEST_TMP/fingerprint"
secret_key=$(gpg --homedir "$keyhome" --batch --pinentry-mode loopback --passphrase "$passphrase" --armor --export-secret-keys 2>/dev/null)
gpg --homedir "$keyhome" --export --output "$TEST_TMP/keyring.gpg" 2>/dev/null
gpgconf --homedir "$keyhome" --kill all >/dev/null 2>&1 || true

# Nothing of the user's: a home folder without .gnupg, which must stay without one.
fake_home="$TEST_TMP/home"
mkdir -p "$fake_home"
export HOME="$fake_home"
unset GNUPGHOME

sign_with() {
    env LINUX_SIGNING_KEY="$secret_key" LINUX_SIGNING_KEY_PASSPHRASE="${2:-$passphrase}" \
        "$sign" --archive "$archive" --fingerprint-file "${1:-$TEST_TMP/fingerprint}"
}

assert_exit 0 sign_with
assert_exit 0 test -s "$archive.sig"
assert_exit 0 "$verify" --archive "$archive" --signature "$archive.sig" --keyring "$TEST_TMP/keyring.gpg" --fingerprint-file "$TEST_TMP/fingerprint"
assert_output_contains "signed by $fingerprint"

# A changed archive no longer verifies.
cp "$archive" "$TEST_TMP/tampered.tar.gz"
printf 'X' >> "$TEST_TMP/tampered.tar.gz"
assert_exit 1 "$verify" --archive "$TEST_TMP/tampered.tar.gz" --signature "$archive.sig" --keyring "$TEST_TMP/keyring.gpg" --fingerprint-file "$TEST_TMP/fingerprint"

# Another fingerprint in the file: signing refuses, and verifying a valid signature refuses.
printf 'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB\n' > "$TEST_TMP/other-fingerprint"
rm -f "$archive.sig"
assert_exit 1 sign_with "$TEST_TMP/other-fingerprint"
assert_exit 1 test -e "$archive.sig"
assert_exit 0 sign_with
assert_exit 1 "$verify" --archive "$archive" --signature "$archive.sig" --keyring "$TEST_TMP/keyring.gpg" --fingerprint-file "$TEST_TMP/other-fingerprint"

# A fingerprint file that is not 40 uppercase hex digits is a usage error.
printf 'abc\n' > "$TEST_TMP/bad-fingerprint"
assert_exit 2 sign_with "$TEST_TMP/bad-fingerprint"
assert_exit 2 "$verify" --archive "$archive" --signature "$archive.sig" --keyring "$TEST_TMP/keyring.gpg" --fingerprint-file "$TEST_TMP/bad-fingerprint"

# A wrong passphrase: no signature is left behind.
rm -f "$archive.sig"
assert_exit 1 sign_with "$TEST_TMP/fingerprint" "wrong passphrase"
assert_exit 1 test -e "$archive.sig"

# A garbage key is refused.
assert_exit 1 env LINUX_SIGNING_KEY="not a key" LINUX_SIGNING_KEY_PASSPHRASE=x "$sign" --archive "$archive" --fingerprint-file "$TEST_TMP/fingerprint"

# A caller's GNUPGHOME is ignored and the real home folder gets no .gnupg.
assert_exit 0 env GNUPGHOME="$TEST_TMP/not-used" LINUX_SIGNING_KEY="$secret_key" LINUX_SIGNING_KEY_PASSPHRASE="$passphrase" "$sign" --archive "$archive" --fingerprint-file "$TEST_TMP/fingerprint"
assert_exit 1 test -e "$TEST_TMP/not-used"
assert_exit 1 test -e "$fake_home/.gnupg"
finish
