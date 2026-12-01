#!/bin/bash
# Verifies the update archive of a release (issue #191): it must hold exactly one Gesto.app without symbolic
# links, signed with the pinned release certificate (verify-signature.sh).
# Usage: verify-zip.sh --certificate-sha1-file FILE [--identifier ID] <Gesto-X.Y.Z.zip>
set -euo pipefail

usage() {
    echo "usage: verify-zip.sh --certificate-sha1-file FILE [--identifier ID] <Gesto-X.Y.Z.zip>" >&2
    exit 2
}

sha1_file=""
identifier="com.gesto.app"
zip=""
while [ $# -gt 0 ]; do
    case "$1" in
        --certificate-sha1-file) [ $# -ge 2 ] || usage; sha1_file=$2; shift 2 ;;
        --identifier) [ $# -ge 2 ] || usage; identifier=$2; shift 2 ;;
        -*) usage ;;
        *) [ -z "$zip" ] || usage; zip=$1; shift ;;
    esac
done
if [ -z "$sha1_file" ] || [ -z "$zip" ]; then usage; fi
[ -f "$zip" ] || { echo "error: $zip not found" >&2; exit 2; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

/usr/bin/ditto -x -k "$zip" "$tmp/x" 2>/dev/null || { echo "error: cannot extract $zip" >&2; exit 1; }

# ls -A lists hidden entries too.
entries=$(ls -A "$tmp/x")
[ "$entries" = "Gesto.app" ] || { echo "error: the archive must contain exactly Gesto.app" >&2; exit 1; }

if [ -n "$(find "$tmp/x/Gesto.app" -type l -print -quit)" ]; then
    echo "error: the archive contains a symbolic link" >&2
    exit 1
fi

# Not exec: the trap must remove the temporary folder afterwards.
status=0
"$(dirname "$0")/verify-signature.sh" --identifier "$identifier" --certificate-sha1-file "$sha1_file" \
    "$tmp/x/Gesto.app" || status=$?
exit "$status"
