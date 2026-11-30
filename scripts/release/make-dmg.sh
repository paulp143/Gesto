#!/bin/bash
# Builds the disk image Gesto-X.Y.Z.dmg with the app and a link to /Applications (issue #130).
# Usage: make-dmg.sh --app PATH --version X.Y.Z [--output DIR]
# Default output: the directory of the app. Prints the path of the image.
# The window layout (size, icon positions, background) is applied through Finder on a writable
# copy of the image, which needs a GUI session. If that fails, the build fails; it never ships a
# plain window silently. The finished image is mounted read-only once to prove that the signature
# of the app inside is intact.
# Environment (all optional):
#   GESTO_DMG_SKIP_LAYOUT=1        Skip the Finder layout. For tests on CI runners without a usable
#                                  Finder only; the release workflow must never set it.
#   GESTO_DMG_LAYOUT_TIMEOUT=SEC   Time limit of one Finder attempt (default 90).
#   GESTO_RETRY_DELAY=SEC          Pause between retries of hdiutil and osascript (default 5).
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
if [ -z "$app" ] || [ -z "$version" ]; then usage; fi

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
if [ ! -f "$background" ] || [ ! -f "$layout" ] || [ ! -f "$here/check-dmg-layout.py" ]; then
    echo "error: layout files are missing" >&2; exit 2
fi

volname=Gesto
volume="/Volumes/$volname"
skip_layout=${GESTO_DMG_SKIP_LAYOUT:-0}
layout_timeout=${GESTO_DMG_LAYOUT_TIMEOUT:-90}
retry_delay=${GESTO_RETRY_DELAY:-5}
[[ "$layout_timeout" =~ ^[1-9][0-9]*$ ]] || { echo "error: GESTO_DMG_LAYOUT_TIMEOUT is not a number" >&2; exit 2; }
[[ "$retry_delay" =~ ^[0-9]+$ ]] || { echo "error: GESTO_RETRY_DELAY is not a number" >&2; exit 2; }

# Finder addresses the volume by name, so a second volume of the same name would be ambiguous.
if [ "$skip_layout" != 1 ]; then
    [ ! -e "$volume" ] || { echo "error: $volume is already mounted; eject it first" >&2; exit 1; }
else
    echo "warning: GESTO_DMG_SKIP_LAYOUT=1, the image gets no window layout" >&2
fi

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
        sleep "$retry_delay"
    done
}

rw="$staging.rw.dmg"
retry hdiutil create -volname "$volname" -srcfolder "$staging" -fs HFS+ -format UDRW -ov "$rw" \
    || { echo "error: hdiutil create failed" >&2; exit 1; }

if [ "$skip_layout" != 1 ]; then
    # Mounted without -nobrowse, because Finder cannot address a hidden volume.
    hdiutil attach "$rw" -noautoopen -mountpoint "$volume" >/dev/null
    rw_mounted=1
    # perl's alarm bounds one attempt: without a GUI session or Automation permission Finder
    # would otherwise block until the Apple event timeout of every single command.
    retry /usr/bin/perl -e 'alarm shift; exec @ARGV' "$layout_timeout" \
        osascript "$layout" "$volname" "$(basename "$app")" \
        || { echo "error: applying the window layout through Finder failed" >&2; rm -f "$rw"; exit 1; }
    # Finder writes .DS_Store a moment after the script ends, so wait until it holds the layout.
    checker="$here/check-dmg-layout.py"
    layout_ok=0
    for _ in $(seq 1 30); do
        sync
        if [ -f "$volume/.DS_Store" ] \
            && /usr/bin/python3 -I "$checker" "$volume/.DS_Store" "$(basename "$app")" >/dev/null 2>&1; then
            layout_ok=1
            break
        fi
        sleep 1
    done
    if [ "$layout_ok" != 1 ]; then
        echo "error: Finder did not store the window layout in .DS_Store:" >&2
        /usr/bin/python3 -I "$checker" "$volume/.DS_Store" "$(basename "$app")" >&2 || true
        rm -f "$rw"
        exit 1
    fi
    # Finder rewrites .DS_Store when the volume is ejected and then drops the icon size and the
    # background, so the file that was just verified is kept and put back below.
    cp "$volume/.DS_Store" "$staging.DS_Store"
    # Finder or Spotlight may still hold the volume for a moment; force only after the retries.
    if ! retry hdiutil detach "$volume" -quiet; then
        hdiutil detach "$volume" -force -quiet >/dev/null
    fi
    rw_mounted=0
    # A -nobrowse mount is not shown in Finder, so nothing rewrites the file again.
    hdiutil attach "$rw" -nobrowse -noautoopen -mountpoint "$mnt" >/dev/null
    mounted=1
    cp "$staging.DS_Store" "$mnt/.DS_Store"
    sync
    hdiutil detach "$mnt" -quiet
    mounted=0
fi

retry hdiutil convert "$rw" -format UDZO -imagekey zlib-level=9 -ov -o "$dmg" \
    || { echo "error: hdiutil convert failed" >&2; rm -f "$rw"; exit 1; }
rm -f "$rw"

hdiutil verify "$dmg" >/dev/null

hdiutil attach "$dmg" -readonly -nobrowse -noautoopen -mountpoint "$mnt" >/dev/null
mounted=1
codesign --verify --deep --strict "$mnt/$(basename "$app")"
if [ "$skip_layout" != 1 ]; then
    /usr/bin/python3 -I "$here/check-dmg-layout.py" "$mnt/.DS_Store" "$(basename "$app")" >&2 \
        || { echo "error: the finished image has no window layout" >&2; exit 1; }
fi
hdiutil detach "$mnt" -quiet
mounted=0

echo "$dmg"
