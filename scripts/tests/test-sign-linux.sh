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
# verify-linux-archive-content.sh: the archive carries the key, the fingerprint and the version of the tag.
check="$scripts_dir/release/verify-linux-archive-content.sh"
tag_key="$TEST_TMP/tag/update-key.gpg"
tag_fingerprint="$TEST_TMP/tag/linux-signing-key.fingerprint"
mkdir -p "$TEST_TMP/tag"
printf 'key bytes\n' > "$tag_key"
printf '0123456789ABCDEF0123456789ABCDEF01234567\n' > "$tag_fingerprint"
make_content_archive() {
    local dir="$TEST_TMP/content/$1"
    mkdir -p "$dir/gesto-1.2.3/share/gesto"
    cp "$tag_key" "$dir/gesto-1.2.3/share/gesto/update-key.gpg"
    cp "$tag_fingerprint" "$dir/gesto-1.2.3/share/gesto/update-key.fingerprint"
    echo "${2:-1.2.3}" > "$dir/gesto-1.2.3/share/gesto/version"
    printf '# Neuerungen in Gesto\n\n## %s\n' "${2:-1.2.3}" > "$dir/gesto-1.2.3/share/gesto/ReleaseNotes.md"
    printf "# What's New in Gesto\n\n## %s\n" "${2:-1.2.3}" > "$dir/gesto-1.2.3/share/gesto/ReleaseNotes.en.md"
    tar -czf "$dir/archive.tar.gz" -C "$dir" gesto-1.2.3
    echo "$dir/archive.tar.gz"
}
good=$(make_content_archive good)
assert_exit 2 "$check" --archive "$good" --version 1.2.3 --key "$tag_key"
assert_exit 2 "$check" --archive "$good" --version 1.2 --key "$tag_key" --fingerprint-file "$tag_fingerprint"
assert_exit 0 "$check" --archive "$good" --version 1.2.3 --key "$tag_key" --fingerprint-file "$tag_fingerprint"
assert_output_contains "carries the key, the fingerprint and version 1.2.3"

# The size cap equals ReleaseFeed.maximumLinuxArchiveBytes: an archive that older clients would reject is not signed.
assert_exit 1 "$check" --archive "$good" --version 1.2.3 --key "$tag_key" --fingerprint-file "$tag_fingerprint" --max-bytes 10
assert_output_contains "accept at most 10"
assert_exit 2 "$check" --archive "$good" --version 1.2.3 --key "$tag_key" --fingerprint-file "$tag_fingerprint" --max-bytes many

other_key="$TEST_TMP/content/other.gpg"
printf 'another key\n' > "$other_key"
assert_exit 1 "$check" --archive "$good" --version 1.2.3 --key "$other_key" --fingerprint-file "$tag_fingerprint"
assert_output_contains "update key is not the key of this tag"

other_fingerprint="$TEST_TMP/content/other.fingerprint"
printf 'FEDCBA9876543210FEDCBA9876543210FEDCBA98\n' > "$other_fingerprint"
assert_exit 1 "$check" --archive "$good" --version 1.2.3 --key "$tag_key" --fingerprint-file "$other_fingerprint"
assert_output_contains "fingerprint is not the fingerprint of this tag"

stale=$(make_content_archive stale 1.2.9)
assert_exit 1 "$check" --archive "$stale" --version 1.2.3 --key "$tag_key" --fingerprint-file "$tag_fingerprint"
assert_output_contains "version file does not hold 1.2.3"

missing="$TEST_TMP/content/missing"
mkdir -p "$missing/gesto-1.2.3/share/gesto"
cp "$tag_key" "$missing/gesto-1.2.3/share/gesto/update-key.gpg"
echo "1.2.3" > "$missing/gesto-1.2.3/share/gesto/version"
tar -czf "$missing/archive.tar.gz" -C "$missing" gesto-1.2.3
assert_exit 1 "$check" --archive "$missing/archive.tar.gz" --version 1.2.3 --key "$tag_key" --fingerprint-file "$tag_fingerprint"
assert_output_contains "update-key.fingerprint is missing"

# A release whose ReleaseNotes.md has no section for the tag is refused (issue #245).
nosection="$TEST_TMP/content/nosection"
mkdir -p "$nosection/gesto-1.2.3/share/gesto"
cp "$tag_key" "$nosection/gesto-1.2.3/share/gesto/update-key.gpg"
cp "$tag_fingerprint" "$nosection/gesto-1.2.3/share/gesto/update-key.fingerprint"
echo "1.2.3" > "$nosection/gesto-1.2.3/share/gesto/version"
printf '# Neuerungen in Gesto\n\n## 1.2.2\n' > "$nosection/gesto-1.2.3/share/gesto/ReleaseNotes.md"
printf "# What's New in Gesto\n\n## 1.2.3\n" > "$nosection/gesto-1.2.3/share/gesto/ReleaseNotes.en.md"
tar -czf "$nosection/archive.tar.gz" -C "$nosection" gesto-1.2.3
assert_exit 1 "$check" --archive "$nosection/archive.tar.gz" --version 1.2.3 --key "$tag_key" --fingerprint-file "$tag_fingerprint"
assert_output_contains "ReleaseNotes.md has no section for 1.2.3"

# The English release notes need the section too (issue #266).
noenglish="$TEST_TMP/content/noenglish"
mkdir -p "$noenglish/gesto-1.2.3/share/gesto"
cp "$tag_key" "$noenglish/gesto-1.2.3/share/gesto/update-key.gpg"
cp "$tag_fingerprint" "$noenglish/gesto-1.2.3/share/gesto/update-key.fingerprint"
echo "1.2.3" > "$noenglish/gesto-1.2.3/share/gesto/version"
printf '# Neuerungen in Gesto\n\n## 1.2.3\n' > "$noenglish/gesto-1.2.3/share/gesto/ReleaseNotes.md"
printf "# What's New in Gesto\n\n## 1.2.2\n" > "$noenglish/gesto-1.2.3/share/gesto/ReleaseNotes.en.md"
tar -czf "$noenglish/archive.tar.gz" -C "$noenglish" gesto-1.2.3
assert_exit 1 "$check" --archive "$noenglish/archive.tar.gz" --version 1.2.3 --key "$tag_key" --fingerprint-file "$tag_fingerprint"
assert_output_contains "ReleaseNotes.en.md has no section for 1.2.3"

# An archive without the English file is refused.
nofile="$TEST_TMP/content/nofile"
mkdir -p "$nofile/gesto-1.2.3/share/gesto"
cp "$tag_key" "$nofile/gesto-1.2.3/share/gesto/update-key.gpg"
cp "$tag_fingerprint" "$nofile/gesto-1.2.3/share/gesto/update-key.fingerprint"
echo "1.2.3" > "$nofile/gesto-1.2.3/share/gesto/version"
printf '# Neuerungen in Gesto\n\n## 1.2.3\n' > "$nofile/gesto-1.2.3/share/gesto/ReleaseNotes.md"
tar -czf "$nofile/archive.tar.gz" -C "$nofile" gesto-1.2.3
assert_exit 1 "$check" --archive "$nofile/archive.tar.gz" --version 1.2.3 --key "$tag_key" --fingerprint-file "$tag_fingerprint"
assert_output_contains "share/gesto/ReleaseNotes.en.md is missing from the archive"

# The parser accepts trailing spaces and CRLF, so an archive with such a heading passes the archive check too.
trailing="$TEST_TMP/content/trailing"
mkdir -p "$trailing/gesto-1.2.3/share/gesto"
cp "$tag_key" "$trailing/gesto-1.2.3/share/gesto/update-key.gpg"
cp "$tag_fingerprint" "$trailing/gesto-1.2.3/share/gesto/update-key.fingerprint"
echo "1.2.3" > "$trailing/gesto-1.2.3/share/gesto/version"
printf '# Neuerungen in Gesto\r\n\r\n## 1.2.3  \r\n' > "$trailing/gesto-1.2.3/share/gesto/ReleaseNotes.md"
printf "# What's New in Gesto\r\n\r\n## 1.2.3  \r\n" > "$trailing/gesto-1.2.3/share/gesto/ReleaseNotes.en.md"
tar -czf "$trailing/archive.tar.gz" -C "$trailing" gesto-1.2.3
assert_exit 0 "$check" --archive "$trailing/archive.tar.gz" --version 1.2.3 --key "$tag_key" --fingerprint-file "$tag_fingerprint"

# A heading must equal the tag exactly: 1.2.30, a suffix and other characters do not count as 1.2.3 (issue #245).
for heading in "1.2.30" "1.2.3-rc" "1x2y3"; do
    wrong="$TEST_TMP/content/wrong-${heading//[^0-9A-Za-z]/_}"
    mkdir -p "$wrong/gesto-1.2.3/share/gesto"
    cp "$tag_key" "$wrong/gesto-1.2.3/share/gesto/update-key.gpg"
    cp "$tag_fingerprint" "$wrong/gesto-1.2.3/share/gesto/update-key.fingerprint"
    echo "1.2.3" > "$wrong/gesto-1.2.3/share/gesto/version"
    printf '# Neuerungen in Gesto\n\n## %s\n' "$heading" > "$wrong/gesto-1.2.3/share/gesto/ReleaseNotes.md"
    printf "# What's New in Gesto\n\n## 1.2.3\n" > "$wrong/gesto-1.2.3/share/gesto/ReleaseNotes.en.md"
    tar -czf "$wrong/archive.tar.gz" -C "$wrong" gesto-1.2.3
    assert_exit 1 "$check" --archive "$wrong/archive.tar.gz" --version 1.2.3 --key "$tag_key" --fingerprint-file "$tag_fingerprint"
    assert_output_contains "ReleaseNotes.md has no section for 1.2.3"
done

finish
