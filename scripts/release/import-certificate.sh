#!/bin/bash
# Imports the release signing certificate into a temporary keychain and checks it (issue #130).
# Usage: import-certificate.sh --keychain ABSOLUTE_PATH --expected-sha1-file FILE
# Environment: SIGNING_CERTIFICATE_P12_BASE64 (the .p12 file, base64) and SIGNING_CERTIFICATE_PASSWORD.
# The certificate must be the pinned one (scripts/release/signing-certificate.sha1) and not expired:
# a different certificate would change the designated requirement and every user would lose the
# Accessibility permission (docs/signing.md). Secrets are never printed.
#
# If a check fails after the keychain was created, the keychain stays; the workflow removes it in an
# `if: always()` step with remove-keychain.sh.
set -euo pipefail

usage() {
    echo "usage: import-certificate.sh --keychain ABSOLUTE_PATH --expected-sha1-file FILE" >&2
    exit 2
}

keychain=""
sha1_file=""
while [ $# -gt 0 ]; do
    case "$1" in
        --keychain) [ $# -ge 2 ] || usage; keychain=$2; shift 2 ;;
        --expected-sha1-file) [ $# -ge 2 ] || usage; sha1_file=$2; shift 2 ;;
        *) usage ;;
    esac
done
if [ -z "$keychain" ] || [ -z "$sha1_file" ]; then usage; fi

# Checks in this order: options, environment, pin file. None of them touches a keychain.
case "$keychain" in
    /*) ;;
    *) echo "error: the keychain path must be absolute" >&2; exit 2 ;;
esac
# Only a dedicated temporary keychain may be created: never one inside a Library/Keychains folder and
# only with a name that starts with "gesto-", so that no keychain of the user can be meant.
case "$keychain" in
    *..*|*/Library/Keychains/*) echo "error: refusing to use $keychain" >&2; exit 2 ;;
esac
case "$(basename "$keychain")" in
    gesto-*.keychain-db) ;;
    *) echo "error: the keychain name must match gesto-*.keychain-db" >&2; exit 2 ;;
esac
if [ -z "${SIGNING_CERTIFICATE_P12_BASE64:-}" ] || [ -z "${SIGNING_CERTIFICATE_PASSWORD:-}" ]; then
    echo "error: SIGNING_CERTIFICATE_P12_BASE64 and SIGNING_CERTIFICATE_PASSWORD must be set" >&2
    exit 2
fi
[ -f "$sha1_file" ] || { echo "error: $sha1_file is missing; see docs/signing.md" >&2; exit 3; }
pinned=$(tr -d '[:space:]' < "$sha1_file" | tr '[:upper:]' '[:lower:]')
[[ "$pinned" =~ ^[0-9a-f]{40}$ ]] || {
    echo "error: $sha1_file does not contain a SHA-1 hash; see docs/signing.md" >&2
    exit 3
}

umask 077
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

keychain_password=$(openssl rand -base64 32)
security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 21600 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"

printf '%s' "$SIGNING_CERTIFICATE_P12_BASE64" | base64 -D > "$work/certificate.p12"
# The password is briefly visible in the process list of this single-use runner (docs/signing.md).
security import "$work/certificate.p12" -k "$keychain" -f pkcs12 \
    -P "$SIGNING_CERTIFICATE_PASSWORD" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$keychain_password" \
    "$keychain" >/dev/null

# Put the temporary keychain first in the user search list and keep the existing ones.
search_list=("$keychain")
while IFS= read -r line; do
    line=${line#*\"}
    search_list+=("${line%\"}")
done < <(security list-keychains -d user)
security list-keychains -d user -s "${search_list[@]}"

# Without -v, so that a self-signed identity that is not trusted is listed as well.
identities=$(security find-identity -p codesigning "$keychain" \
    | grep -E '^[[:space:]]+[0-9]+\) [0-9A-F]{40}' || true)
count=$(printf '%s' "$identities" | grep -c . || true)
if [ "$count" -ne 1 ]; then
    echo "error: expected exactly one signing identity in the certificate file, found $count" >&2
    exit 1
fi
actual=$(printf '%s\n' "$identities" | awk '{print $2}' | tr '[:upper:]' '[:lower:]')
if [ "$actual" != "$pinned" ]; then
    echo "error: the certificate differs from the pinned one (scripts/release/signing-certificate.sha1)" >&2
    exit 1
fi

pem=$(security find-certificate -a -p "$keychain")
if ! printf '%s\n' "$pem" | openssl x509 -noout -checkend 0 >/dev/null; then
    echo "error: the signing certificate has expired" >&2
    exit 1
fi
if ! printf '%s\n' "$pem" | openssl x509 -noout -checkend 15552000 >/dev/null; then
    echo "::warning::the signing certificate expires within 180 days"
fi
printf '%s\n' "$pem" | openssl x509 -noout -enddate
echo "ok: pinned signing certificate imported into $keychain"
