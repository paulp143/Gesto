#!/bin/bash
# Checks ReleaseNotes.md and ReleaseNotes.en.md with the GestoCore parser (issues #245, #266): each file must be valid
# and both must have the same versions, groups and number of items. With --version X.Y.Z both files must also hold a
# valid section "## X.Y.Z". Exit codes: 0 ok, 1 missing file or problems, 2 usage error.
# RELEASE_NOTES_CHECKER replaces the checker command (tests only).
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/../.." && pwd)

usage() {
    echo "usage: check-release-notes.sh [--version X.Y.Z] [--file PATH] [--english-file PATH]" >&2
    exit 2
}

version=""
file="$repo_root/ReleaseNotes.md"
english_file="$repo_root/ReleaseNotes.en.md"
while [ $# -gt 0 ]; do
    case $1 in
        --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
        --file) [ $# -ge 2 ] || usage; file=$2; shift 2 ;;
        --english-file) [ $# -ge 2 ] || usage; english_file=$2; shift 2 ;;
        *) usage ;;
    esac
done

if [ -n "$version" ] && ! [[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
    echo "error: version '$version' is not X.Y.Z" >&2
    exit 2
fi
[ -f "$file" ] || { echo "error: $file not found" >&2; exit 1; }
[ -f "$english_file" ] || { echo "error: $english_file not found" >&2; exit 1; }

args=("$file" "$english_file")
if [ -n "$version" ]; then
    args+=(--version "$version")
fi
if [ -n "${RELEASE_NOTES_CHECKER:-}" ]; then
    exec "$RELEASE_NOTES_CHECKER" "${args[@]}"
fi
exec swift run --package-path "$repo_root/GestoCore" --quiet ReleaseNotesCheck "${args[@]}"
