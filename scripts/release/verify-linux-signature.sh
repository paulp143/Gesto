#!/bin/bash
# Checks the signature of a Linux update archive the way the app does (issue #209): gpgv against a keyring, with a
# private home folder. Besides the exit status it requires exactly one VALIDSIG whose primary key fingerprint is the
# one in the fingerprint file, so a signature by any other key fails even if the keyring holds it.
# Usage: verify-linux-signature.sh --archive <file> --signature <file> --keyring <file> --fingerprint-file <file>
set -euo pipefail

usage() {
    echo "usage: verify-linux-signature.sh --archive <file> --signature <file> --keyring <file> --fingerprint-file <file>" >&2
    exit 2
}

archive=""
signature=""
keyring=""
fingerprint_file=""
while [ $# -gt 0 ]; do
    case "$1" in
        --archive) [ $# -ge 2 ] || usage; archive=$2; shift 2 ;;
        --signature) [ $# -ge 2 ] || usage; signature=$2; shift 2 ;;
        --keyring) [ $# -ge 2 ] || usage; keyring=$2; shift 2 ;;
        --fingerprint-file) [ $# -ge 2 ] || usage; fingerprint_file=$2; shift 2 ;;
        *) usage ;;
    esac
done
[ -n "$archive" ] && [ -n "$signature" ] && [ -n "$keyring" ] && [ -n "$fingerprint_file" ] || usage

if ! command -v gpgv >/dev/null 2>&1; then
    echo "error: gpgv is required to verify the Linux archive." >&2
    exit 1
fi
for file in "$archive" "$signature" "$keyring" "$fingerprint_file"; do
    [ -f "$file" ] || { echo "error: $file not found" >&2; exit 2; }
done

expected=$(tr -d '[:space:]' < "$fingerprint_file")
if [[ ! "$expected" =~ ^[0-9A-F]{40}$ ]]; then
    echo "error: $fingerprint_file must hold 40 uppercase hex digits." >&2
    exit 2
fi

home=$(mktemp -d)
chmod 0700 "$home"
trap 'rm -rf -- "$home"' EXIT

status=0
output=$(gpgv --homedir "$home" --keyring "$keyring" --status-fd 1 -- "$signature" "$archive" 2>/dev/null) || status=$?
if [ "$status" -ne 0 ]; then
    echo "error: gpgv rejected the signature (exit $status)." >&2
    exit 1
fi

# VALIDSIG <fingerprint> <date> <timestamp> <expire> <version> <reserved> <pubkey-algo> <hash-algo> <class> <primary-fingerprint>
valid=$(printf '%s\n' "$output" | grep -c '^\[GNUPG:\] VALIDSIG ' || true)
primary=$(printf '%s\n' "$output" | awk '/^\[GNUPG:\] VALIDSIG / { print $NF }')
if [ "$valid" -ne 1 ] || [ "$primary" != "$expected" ]; then
    echo "error: the signature is not by the key in $fingerprint_file." >&2
    exit 1
fi
echo "ok: $archive is signed by $expected"
