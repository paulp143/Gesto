#!/bin/bash
# Deletes the temporary signing keychain; safe to run when it does not exist (issue #130).
# Usage: remove-keychain.sh --keychain ABSOLUTE_PATH
# Only an absolute path to a dedicated keychain (name gesto-*.keychain-db, not inside a
# Library/Keychains folder) is accepted, so that no keychain of the user can ever be deleted.
set -euo pipefail

usage() {
    echo "usage: remove-keychain.sh --keychain ABSOLUTE_PATH" >&2
    exit 2
}

keychain=""
while [ $# -gt 0 ]; do
    case "$1" in
        --keychain) [ $# -ge 2 ] || usage; keychain=$2; shift 2 ;;
        *) usage ;;
    esac
done
[ -n "$keychain" ] || usage
case "$keychain" in
    /*) ;;
    *) echo "error: the keychain path must be absolute" >&2; exit 2 ;;
esac
# Only a dedicated temporary keychain may be deleted: never one inside a Library/Keychains folder and
# only with a name that starts with "gesto-", so that no keychain of the user can be meant.
case "$keychain" in
    *..*|*/Library/Keychains/*) echo "error: refusing to delete $keychain" >&2; exit 2 ;;
esac
case "$(basename "$keychain")" in
    gesto-*.keychain-db) ;;
    *) echo "error: the keychain name must match gesto-*.keychain-db" >&2; exit 2 ;;
esac

# delete-keychain also removes it from the search list.
security delete-keychain "$keychain" >/dev/null 2>&1 || true
