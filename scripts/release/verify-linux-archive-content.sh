#!/bin/bash
# Checks what a Linux update archive carries before it is signed (issue #209): the update key and its fingerprint
# are the ones of the checked-out repository, and the version file holds the version of the tag. The build job runs in
# a container image the signing job does not control, so the signing job does not trust the archive's contents.
# Usage: verify-linux-archive-content.sh --archive <file> --version <X.Y.Z> --key <file> --fingerprint-file <file> [--max-bytes N]
set -euo pipefail

usage() {
    echo "usage: verify-linux-archive-content.sh --archive <file> --version <X.Y.Z> --key <file> --fingerprint-file <file> [--max-bytes N]" >&2
    exit 2
}

archive=""
version=""
key=""
fingerprint_file=""
# Must equal ReleaseFeed.maximumLinuxArchiveBytes; older clients reject larger archives.
max_bytes=134217728
while [ $# -gt 0 ]; do
    case "$1" in
        --archive) [ $# -ge 2 ] || usage; archive=$2; shift 2 ;;
        --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
        --key) [ $# -ge 2 ] || usage; key=$2; shift 2 ;;
        --fingerprint-file) [ $# -ge 2 ] || usage; fingerprint_file=$2; shift 2 ;;
        --max-bytes) [ $# -ge 2 ] || usage; max_bytes=$2; shift 2 ;;
        *) usage ;;
    esac
done
[ -n "$archive" ] && [ -n "$version" ] && [ -n "$key" ] && [ -n "$fingerprint_file" ] || usage

[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: version '$version' is not X.Y.Z." >&2; exit 2; }
for file in "$archive" "$key" "$fingerprint_file"; do
    [ -f "$file" ] || { echo "error: $file not found" >&2; exit 2; }
done

[[ "$max_bytes" =~ ^[0-9]+$ ]] || { echo "error: --max-bytes must be a number" >&2; exit 2; }
size=$(wc -c < "$archive" | tr -d '[:space:]')
if [ "$size" -gt "$max_bytes" ]; then
    echo "error: $archive has $size bytes; older Gesto versions accept at most $max_bytes" >&2
    exit 1
fi

expected=$(tr -d '[:space:]' < "$fingerprint_file")
if [[ ! "$expected" =~ ^[0-9A-F]{40}$ ]]; then
    echo "error: $fingerprint_file must hold 40 uppercase hex digits." >&2
    exit 2
fi

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
tar -xzf "$archive" -C "$work" --no-same-owner
top="$work/gesto-$version"
# shellcheck source=gnome-extension-files.sh
source "$(dirname -- "$0")/gnome-extension-files.sh"
for name in share/gesto/update-key.gpg share/gesto/update-key.fingerprint share/gesto/version share/gesto/ReleaseNotes.md share/gesto/ReleaseNotes.en.md \
    "${gnome_extension_files[@]/#/share/gesto/gnome-extension/}"; do
    [ -f "$top/$name" ] || { echo "error: $name is missing from the archive." >&2; exit 1; }
done

if ! cmp -s -- "$key" "$top/share/gesto/update-key.gpg"; then
    echo "error: the archive's update key is not the key of this tag." >&2
    exit 1
fi
if [ "$(tr -d '[:space:]' < "$top/share/gesto/update-key.fingerprint")" != "$expected" ]; then
    echo "error: the archive's fingerprint is not the fingerprint of this tag." >&2
    exit 1
fi
if [ "$(tr -d '\n' < "$top/share/gesto/version")" != "$version" ]; then
    echo "error: the archive's version file does not hold $version." >&2
    exit 1
fi
if ! grep -qE -- "\"version-name\": \"${version//./\\.}\"" "$top/share/gesto/gnome-extension/metadata.json"; then
    echo "error: the archive's GNOME Shell extension metadata.json does not name version $version." >&2
    exit 1
fi
# The parser accepts trailing spaces and CRLF, so the archive check accepts them too (issue #245). Both languages
# need the section (issue #266).
for notes in ReleaseNotes.md ReleaseNotes.en.md; do
    if ! grep -qE -- "^## ${version//./\\.}[[:space:]]*\$" "$top/share/gesto/$notes"; then
        echo "error: the archive's $notes has no section for $version." >&2
        exit 1
    fi
done
echo "ok: the archive carries the key, the fingerprint and version $version of this tag"
