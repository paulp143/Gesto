#!/bin/bash
# Builds the disk image Gesto-X.Y.Z.dmg with the app and a link to /Applications (issue #130).
# Usage: make-dmg.sh --app PATH --version X.Y.Z [--output DIR]
# Default output: the directory of the app. Prints the path of the image.
# The image is mounted read-only once to prove that the signature of the app inside is intact.
set -euo pipefail

usage() {
    echo "usage: make-dmg.sh --app PATH --version X.Y.Z [--output DIR]" >&2
    exit 2
}

app=""
version=""
output=""
while [ $# -gt 0 ]; do
    case "$1" in
        --app) [ $# -ge 2 ] || usage; app=$2; shift 2 ;;
        --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
        --output) [ $# -ge 2 ] || usage; output=$2; shift 2 ;;
        *) usage ;;
    esac
done
[ -n "$app" ] && [ -n "$version" ] || usage

[ -d "$app" ] || { echo "error: $app not found" >&2; exit 2; }
version_re='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$version" =~ $version_re ]] || { echo "error: version '$version' is not X.Y.Z" >&2; exit 2; }

app=$(cd "$(dirname "$app")" && pwd)/$(basename "$app")
[ -n "$output" ] || output=$(dirname "$app")
mkdir -p "$output"
output=$(cd "$output" && pwd)

staging=$(mktemp -d)
mnt=$(mktemp -d)
mounted=0
cleanup() {
    if [ "$mounted" = 1 ]; then hdiutil detach "$mnt" -quiet || true; fi
    rm -rf "$staging" "$mnt"
}
trap cleanup EXIT

ditto "$app" "$staging/$(basename "$app")"
ln -s /Applications "$staging/Applications"

dmg="$output/Gesto-$version.dmg"
rm -f "$dmg"

# hdiutil create sometimes fails on CI runners with "Resource busy"; retry a few times.
for attempt in 1 2 3; do
    if hdiutil create -volname Gesto -srcfolder "$staging" -fs HFS+ -format UDZO \
        -imagekey zlib-level=9 -ov "$dmg" >/dev/null; then
        break
    fi
    [ "$attempt" -lt 3 ] || { echo "error: hdiutil create failed" >&2; exit 1; }
    sleep 5
done

hdiutil verify "$dmg" >/dev/null

hdiutil attach "$dmg" -readonly -nobrowse -noautoopen -mountpoint "$mnt" >/dev/null
mounted=1
codesign --verify --deep --strict "$mnt/$(basename "$app")"
hdiutil detach "$mnt" -quiet
mounted=0

echo "$dmg"
