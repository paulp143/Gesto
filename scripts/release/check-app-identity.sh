#!/bin/bash
# Checks the identity of a built app: bundle identifier, name, display name and icon name (issue #141).
# Usage: check-app-identity.sh --identifier ID --name NAME --icon ICON <App.app>
# Release builds must keep com.gesto.app / Gesto / AppIcon; Debug builds are com.gesto.app.debug /
# Gesto Debug / AppIcon-Debug. build-app.sh and the CI Debug job call this script.
# Exit codes: 0 identity matches, 1 mismatch (every wrong key is reported), 2 usage error.
set -euo pipefail

usage() {
    echo "usage: check-app-identity.sh --identifier ID --name NAME --icon ICON <App.app>" >&2
    exit 2
}

identifier=""
name=""
icon=""
app=""
while [ $# -gt 0 ]; do
    case "$1" in
        --identifier) [ $# -ge 2 ] || usage; identifier=$2; shift 2 ;;
        --name) [ $# -ge 2 ] || usage; name=$2; shift 2 ;;
        --icon) [ $# -ge 2 ] || usage; icon=$2; shift 2 ;;
        -*) usage ;;
        *) [ -z "$app" ] || usage; app=$1; shift ;;
    esac
done
[ -n "$identifier" ] && [ -n "$name" ] && [ -n "$icon" ] && [ -n "$app" ] || usage

plist="$app/Contents/Info.plist"
[ -f "$plist" ] || { echo "error: $plist not found" >&2; exit 2; }

failed=0
# check_key <key> <expected>: reads the key from Info.plist; a missing key is reported as <missing>.
check_key() {
    local actual
    actual=$(/usr/libexec/PlistBuddy -c "Print :$1" "$plist" 2>/dev/null) || actual="<missing>"
    if [ "$actual" != "$2" ]; then
        echo "error: $1 is '$actual', expected '$2'" >&2
        failed=1
    fi
}

check_key CFBundleIdentifier "$identifier"
check_key CFBundleName "$name"
check_key CFBundleDisplayName "$name"
check_key CFBundleIconName "$icon"

[ "$failed" -eq 0 ] || exit 1
echo "ok: $app is $identifier \"$name\" with icon $icon"
