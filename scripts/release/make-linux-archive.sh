#!/bin/bash
# Builds the reproducible Linux update archive gesto-<X.Y.Z>-linux-amd64.tar.gz (issue #209) from a staged install
# (the output of build-linux.sh). The archive is what the in-app update downloads and what install-user.sh runs
# from: one top folder gesto-<X.Y.Z> with bin/, share/ and install-user.sh, plain ustar, owner 0, sorted names,
# a fixed modification time and no gzip timestamp, so two runs on the same input give the same bytes.
# Usage: make-linux-archive.sh --stage <dir> --version <X.Y.Z> --output <dir> [--epoch <unix-ts>] [--require-key]
# Prints the path of the created archive. With --require-key it fails unless the stage holds share/gesto/update-key.gpg
# and share/gesto/update-key.fingerprint
# (a release must carry the key that verifies the next update).
set -euo pipefail

usage() {
    echo "usage: make-linux-archive.sh --stage <dir> --version <X.Y.Z> --output <dir> [--epoch <unix-ts>] [--require-key]" >&2
    exit 2
}

repo_root=$(cd -- "$(dirname -- "$0")/../.." && pwd)

stage=""
version=""
output=""
epoch=""
require_key=0
while [ $# -gt 0 ]; do
    case "$1" in
        --stage) [ $# -ge 2 ] || usage; stage=$2; shift 2 ;;
        --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
        --output) [ $# -ge 2 ] || usage; output=$2; shift 2 ;;
        --epoch) [ $# -ge 2 ] || usage; epoch=$2; shift 2 ;;
        --require-key) require_key=1; shift ;;
        *) usage ;;
    esac
done

[ -n "$stage" ] && [ -n "$version" ] && [ -n "$output" ] || usage

version_re='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$version" =~ $version_re ]] || { echo "error: version '$version' is not X.Y.Z" >&2; exit 2; }

if [ -z "$epoch" ]; then
    if [ -n "${SOURCE_DATE_EPOCH:-}" ]; then
        epoch="$SOURCE_DATE_EPOCH"
    elif command -v git >/dev/null 2>&1 && git rev-parse --git-dir >/dev/null 2>&1; then
        epoch=$(git log -1 --format=%ct 2>/dev/null || echo 0)
    else
        epoch=0
    fi
fi
[[ "$epoch" =~ ^[0-9]+$ ]] || { echo "error: epoch '$epoch' must be a non-negative integer" >&2; exit 2; }

if [ "$(uname -s)" != "Linux" ]; then
    echo "error: make-linux-archive.sh needs Linux." >&2
    exit 1
fi
# The options that make the archive reproducible are GNU tar's.
if ! tar --version 2>/dev/null | grep -q 'GNU tar'; then
    echo "error: GNU tar is required to build the Linux archive." >&2
    exit 1
fi

for bin in gesto gesto-agent gesto-settings gesto-update; do
    if [ ! -x "$stage/bin/$bin" ]; then
        echo "error: missing staged binary: $stage/bin/$bin" >&2
        exit 1
    fi
done
# shellcheck source=gnome-extension-files.sh
source "$repo_root/scripts/release/gnome-extension-files.sh"
for file in share/gesto/setup-permissions.sh share/gesto/version share/gesto/ReleaseNotes.md share/gesto/ReleaseNotes.en.md \
    "${gnome_extension_files[@]/#/share/gesto/gnome-extension/}"; do
    if [ ! -f "$stage/$file" ]; then
        echo "error: missing staged file: $stage/$file" >&2
        exit 1
    fi
done
if [ "$(tr -d '\n' < "$stage/share/gesto/version")" != "$version" ]; then
    echo "error: $stage/share/gesto/version does not hold $version; stage with build-linux.sh --version $version." >&2
    exit 1
fi
if [ "$require_key" -eq 1 ] && { [ ! -f "$stage/share/gesto/update-key.gpg" ] || [ ! -f "$stage/share/gesto/update-key.fingerprint" ]; }; then
    echo "error: $stage/share/gesto/update-key.gpg and update-key.fingerprint are missing; a release archive must carry the update key and its fingerprint." >&2
    exit 1
fi
if [ -n "$(find "$stage" -type l -print -quit)" ]; then
    echo "error: the stage holds a symbolic link; the archive format has none." >&2
    exit 1
fi
installer="$repo_root/GestoLinux/scripts/install-user.sh"
if [ ! -f "$installer" ]; then
    echo "error: missing $installer" >&2
    exit 1
fi

top="gesto-$version"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p -- "$tmp/$top"
cp -R -- "$stage/bin" "$stage/share" "$tmp/$top/"
# Test code never ships: neither the extension's tests nor the program that drives it in a test session.
rm -rf -- "${tmp:?}/$top/share/gesto/gnome-extension/tests" "${tmp:?}/$top/bin/gesto-testbed"
install -m 0755 -- "$installer" "$tmp/$top/install-user.sh"

# Owner and group are 0 in the archive, so the modes are the only thing left to fix: folders and scripts and binaries
# are executable, everything else is not.
find "$tmp/$top" -type d -exec chmod 0755 {} +
find "$tmp/$top" -type f -exec chmod 0644 {} +
find "$tmp/$top/bin" -type f -exec chmod 0755 {} +
find "$tmp/$top" -type f -name '*.sh' -exec chmod 0755 {} +
find "$tmp/$top" -exec touch -h -d "@$epoch" {} +

mkdir -p -- "$output"
output=$(cd -- "$output" && pwd)
archive="$output/gesto-$version-linux-amd64.tar.gz"
tar --format=ustar --sort=name --owner=0 --group=0 --numeric-owner --mtime="@$epoch" -C "$tmp" -cf - "$top" \
    | gzip -n -9 > "$archive"
echo "$archive"
