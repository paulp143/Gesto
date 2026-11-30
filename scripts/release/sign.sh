#!/bin/bash
# Signs an app or a disk image with a codesign identity (issues #129, #130).
# Usage: sign.sh --identity <SHA-1|-> [--keychain PATH] <App.app|file.dmg>
# The identity "-" signs ad-hoc; it is only meant for tests and local experiments.
set -euo pipefail

usage() {
    echo "usage: sign.sh --identity <SHA-1|-> [--keychain PATH] <App.app|file.dmg>" >&2
    exit 2
}

identity=""
keychain=""
target=""
while [ $# -gt 0 ]; do
    case "$1" in
        --identity) [ $# -ge 2 ] || usage; identity=$2; shift 2 ;;
        --keychain) [ $# -ge 2 ] || usage; keychain=$2; shift 2 ;;
        -*) usage ;;
        *) [ -z "$target" ] || usage; target=$1; shift ;;
    esac
done
if [ -z "$identity" ] || [ -z "$target" ]; then usage; fi
[ -e "$target" ] || { echo "error: $target not found" >&2; exit 2; }

kc_args=()
[ -z "$keychain" ] || kc_args=(--keychain "$keychain")

case "$target" in
    *.app)
        if [ -d "$target/Contents/Frameworks" ] || [ -d "$target/Contents/PlugIns" ]; then
            echo "error: nested code is not supported; sign it inside-out here first" >&2
            exit 1
        fi
        # Developer ID later: replace --timestamp=none with --timestamp (notarization requires a secure
        # timestamp); see docs/signing.md.
        codesign --force --options runtime --timestamp=none --sign "$identity" \
            ${kc_args[@]+"${kc_args[@]}"} "$target"
        ;;
    *.dmg)
        codesign --force --timestamp=none --sign "$identity" \
            ${kc_args[@]+"${kc_args[@]}"} "$target"
        ;;
    *)
        echo "error: $target is neither an .app nor a .dmg" >&2
        exit 2
        ;;
esac
