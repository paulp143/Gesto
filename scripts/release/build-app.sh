#!/bin/bash
# Builds the universal Release app without signing and checks version, identity and architectures
# (issues #128, #141). The identity check keeps Release on com.gesto.app / Gesto / AppIcon.
# Usage: build-app.sh --version X.Y.Z --build N [--output DIR]
# Prints the path of the built Gesto.app. Default output: <repo>/build/release (git-ignored).
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/../.." && pwd)

usage() {
    echo "usage: build-app.sh --version X.Y.Z --build N [--output DIR]" >&2
    exit 2
}

version=""
build=""
output="$repo_root/build/release"
while [ $# -gt 0 ]; do
    case "$1" in
        --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
        --build) [ $# -ge 2 ] || usage; build=$2; shift 2 ;;
        --output) [ $# -ge 2 ] || usage; output=$2; shift 2 ;;
        *) usage ;;
    esac
done

if [ -z "$version" ] || [ -z "$build" ]; then usage; fi
version_re='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$version" =~ $version_re ]] || { echo "error: version '$version' is not X.Y.Z" >&2; exit 2; }
[[ "$build" =~ ^[0-9]+$ ]] || { echo "error: build '$build' is not a number" >&2; exit 2; }

mkdir -p "$output"
output=$(cd "$output" && pwd)
rm -rf "$output/Gesto.app"

# ARCHS and ONLY_ACTIVE_ARCH are set explicitly so that a universal build does not depend on defaults.
# CODE_SIGNING_ALLOWED=NO also wins over a local Signing.local.xcconfig; signing happens in sign.sh.
xcodebuild -project "$repo_root/GestoMac/Gesto.xcodeproj" -scheme Gesto -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$output/DerivedData" \
    ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
    MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" \
    CODE_SIGNING_ALLOWED=NO build

ditto "$output/DerivedData/Build/Products/Release/Gesto.app" "$output/Gesto.app"

plist="$output/Gesto.app/Contents/Info.plist"
actual_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")
actual_build=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")
if [ "$actual_version" != "$version" ] || [ "$actual_build" != "$build" ]; then
    echo "error: Info.plist has $actual_version ($actual_build), expected $version ($build)" >&2
    exit 1
fi

# Release must keep the release identity; only Debug builds get com.gesto.app.debug (issue #141).
# Output goes to stderr so that stdout still ends with the app path.
"$repo_root/scripts/release/check-app-identity.sh" \
    --identifier com.gesto.app --name Gesto --icon AppIcon --forbid-icon AppIcon-Debug "$output/Gesto.app" >&2

archs=$(lipo -archs "$output/Gesto.app/Contents/MacOS/Gesto")
for arch in arm64 x86_64; do
    case " $archs " in
        *" $arch "*) ;;
        *) echo "error: $arch missing from the binary (found: $archs)" >&2; exit 1 ;;
    esac
done

echo "$output/Gesto.app"
