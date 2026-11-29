#!/bin/bash
# Builds the disk image Gesto-X.Y.Z.dmg with the app and a link to /Applications (issue #130).
# Usage: make-dmg.sh --app PATH --version X.Y.Z [--output DIR]
# Default output: the directory of the app. Prints the path of the image.
# The window layout (size, icon positions, background) is applied through Finder on a writable
# copy of the image, which needs a GUI session. If that fails, the build fails; it never ships a
# plain window silently. The finished image is mounted read-only once to prove that the signature
# of the app inside is intact.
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

here=$(cd "$(dirname "$0")" && pwd)
background="$here/../assets/dmg-background.png"
layout="$here/dmg-layout.applescript"
[ -f "$background" ] && [ -f "$layout" ] || { echo "error: layout files are missing" >&2; exit 2; }

volname=Gesto
volume="/Volumes/$volname"
# Finder addresses the volume by name, so a second volume of the same name would be ambiguous.
[ ! -e "$volume" ] || { echo "error: $volume is already mounted; eject it first" >&2; exit 1; }

staging=$(mktemp -d)
mnt=$(mktemp -d)
mounted=0
rw_mounted=0
cleanup() {
    if [ "$rw_mounted" = 1 ]; then hdiutil detach "$volume" -force -quiet || true; fi
    if [ "$mounted" = 1 ]; then hdiutil detach "$mnt" -quiet || true; fi
    rm -rf "$staging" "$mnt" "${rw:-}"
}
trap cleanup EXIT

ditto "$app" "$staging/$(basename "$app")"
ln -s /Applications "$staging/Applications"
mkdir "$staging/.background"
cp "$background" "$staging/.background/background.png"
chflags hidden "$staging/.background"

dmg="$output/Gesto-$version.dmg"
rm -f "$dmg"

# hdiutil sometimes fails on CI runners with "Resource busy"; retry a few times.
retry() {
    local attempt
    for attempt in 1 2 3; do
        if "$@" >/dev/null; then return 0; fi
        [ "$attempt" -lt 3 ] || return 1
        sleep 5
    done
}

rw="$staging.rw.dmg"
retry hdiutil create -volname "$volname" -srcfolder "$staging" -fs HFS+ -format UDRW -ov "$rw" \
    || { echo "error: hdiutil create failed" >&2; exit 1; }

# Mounted without -nobrowse, because Finder cannot address a hidden volume.
hdiutil attach "$rw" -noautoopen -mountpoint "$volume" >/dev/null
rw_mounted=1
retry osascript "$layout" "$volname" "$(basename "$app")" \
    || { echo "error: applying the window layout through Finder failed" >&2; rm -f "$rw"; exit 1; }
[ -f "$volume/.DS_Store" ] || { echo "error: Finder did not write .DS_Store" >&2; rm -f "$rw"; exit 1; }
sync
hdiutil detach "$volume" -quiet
rw_mounted=0

retry hdiutil convert "$rw" -format UDZO -imagekey zlib-level=9 -ov -o "$dmg" \
    || { echo "error: hdiutil convert failed" >&2; rm -f "$rw"; exit 1; }
rm -f "$rw"

hdiutil verify "$dmg" >/dev/null

hdiutil attach "$dmg" -readonly -nobrowse -noautoopen -mountpoint "$mnt" >/dev/null
mounted=1
codesign --verify --deep --strict "$mnt/$(basename "$app")"
hdiutil detach "$mnt" -quiet
mounted=0

echo "$dmg"
