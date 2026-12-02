#!/bin/bash
# Verifies the update archive of a release (issue #191): it must not be larger than the app accepts, and hold
# exactly one Gesto.app without symbolic links, signed with the pinned release certificate (verify-signature.sh).
# Usage: verify-zip.sh --certificate-sha1-file FILE [--identifier ID] [--max-bytes N] <Gesto-X.Y.Z.zip>
set -euo pipefail

usage() {
    echo "usage: verify-zip.sh --certificate-sha1-file FILE [--identifier ID] [--max-bytes N] <Gesto-X.Y.Z.zip>" >&2
    exit 2
}

sha1_file=""
identifier="com.gesto.app"
# The largest archive the app downloads: ReleaseFeed.maximumInstallArchiveBytes (50 MiB). A larger one would make
# every installed app fall back to the release page without a word. test-make-zip.sh checks that both agree.
max_bytes=52428800
zip=""
while [ $# -gt 0 ]; do
    case "$1" in
        --certificate-sha1-file) [ $# -ge 2 ] || usage; sha1_file=$2; shift 2 ;;
        --identifier) [ $# -ge 2 ] || usage; identifier=$2; shift 2 ;;
        --max-bytes) [ $# -ge 2 ] || usage; max_bytes=$2; shift 2 ;;
        -*) usage ;;
        *) [ -z "$zip" ] || usage; zip=$1; shift ;;
    esac
done
if [ -z "$sha1_file" ] || [ -z "$zip" ]; then usage; fi
[ -f "$zip" ] || { echo "error: $zip not found" >&2; exit 2; }
[[ "$max_bytes" =~ ^[0-9]+$ ]] || { echo "error: --max-bytes must be a number" >&2; exit 2; }

size=$(wc -c < "$zip" | tr -d '[:space:]')
if [ "$size" -gt "$max_bytes" ]; then
    echo "error: $zip has $size bytes; the app accepts at most $max_bytes" >&2
    exit 1
fi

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
