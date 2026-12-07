#!/bin/bash
# Signs a Linux update archive with the release key (issue #209): writes <archive>.sig next to it, a binary detached
# signature that the in-app update checks with gpgv against the key shipped in the install.
# Usage: sign-linux.sh --archive <file> --fingerprint-file <file>
# Environment: LINUX_SIGNING_KEY (the ASCII-armored secret key), LINUX_SIGNING_KEY_PASSPHRASE (its passphrase).
# The fingerprint file holds the 40 uppercase hex digits of the primary key; the script refuses a key whose
# fingerprint differs, so a wrong secret never signs. A private GNUPGHOME is made and removed, whatever the caller
# has set, and the secrets only travel through standard input and a file descriptor, never through arguments.
set -euo pipefail

usage() {
    echo "usage: sign-linux.sh --archive <file> --fingerprint-file <file>" >&2
    exit 2
}

archive=""
fingerprint_file=""
while [ $# -gt 0 ]; do
    case "$1" in
        --archive) [ $# -ge 2 ] || usage; archive=$2; shift 2 ;;
        --fingerprint-file) [ $# -ge 2 ] || usage; fingerprint_file=$2; shift 2 ;;
        *) usage ;;
    esac
done
[ -n "$archive" ] && [ -n "$fingerprint_file" ] || usage

if [ -z "${LINUX_SIGNING_KEY:-}" ] || [ -z "${LINUX_SIGNING_KEY_PASSPHRASE+x}" ]; then
    echo "error: LINUX_SIGNING_KEY and LINUX_SIGNING_KEY_PASSPHRASE must be set." >&2
    exit 2
fi
if ! command -v gpg >/dev/null 2>&1; then
    echo "error: gpg is required to sign the Linux archive." >&2
    exit 1
fi
[ -f "$archive" ] || { echo "error: $archive not found" >&2; exit 2; }
[ -f "$fingerprint_file" ] || { echo "error: $fingerprint_file not found" >&2; exit 2; }

expected=$(tr -d '[:space:]' < "$fingerprint_file")
if [[ ! "$expected" =~ ^[0-9A-F]{40}$ ]]; then
    echo "error: $fingerprint_file must hold 40 uppercase hex digits." >&2
    exit 2
fi

GNUPGHOME=$(mktemp -d)
export GNUPGHOME
chmod 0700 "$GNUPGHOME"
cleanup() {
    gpgconf --homedir "$GNUPGHOME" --kill all >/dev/null 2>&1 || true
    rm -rf -- "$GNUPGHOME"
}
trap cleanup EXIT

printf '%s\n' "$LINUX_SIGNING_KEY" | gpg --batch --quiet --import 2>/dev/null || {
    echo "error: the signing key could not be imported." >&2
    exit 1
}

# The primary key of the first secret key is the one the fingerprint file names.
actual=$(gpg --batch --with-colons --fingerprint --list-secret-keys 2>/dev/null | awk -F: '/^sec/ { s = 1 } s && /^fpr/ { print $10; exit }')
if [ "$actual" != "$expected" ]; then
    echo "error: the signing key's fingerprint is not the one in $fingerprint_file." >&2
    exit 1
fi

signature="$archive.sig"
rm -f -- "$signature"
if ! gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-fd 3 --local-user "$expected" \
    --digest-algo SHA512 --detach-sign --output "$signature" -- "$archive" 3<<<"$LINUX_SIGNING_KEY_PASSPHRASE" 2>/dev/null; then
    rm -f -- "$signature"
    echo "error: signing failed (wrong passphrase?)." >&2
    exit 1
fi
echo "$signature"
