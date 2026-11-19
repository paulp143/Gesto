#!/bin/bash
# Deletes the temporary signing keychain; safe to run when it does not exist (issue #130).
# Usage: remove-keychain.sh --keychain ABSOLUTE_PATH
# Only absolute paths are accepted, so that a name such as login.keychain-db can never resolve to a
# keychain of the user.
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

# delete-keychain also removes it from the search list.
security delete-keychain "$keychain" >/dev/null 2>&1 || true
