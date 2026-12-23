#!/bin/bash
# Builds a reproducible .deb package for Gesto on Linux (amd64, issue #173).
# Usage: make-deb.sh --stage <dir> --version <X.Y.Z> --output <dir> [--arch amd64] [--epoch <unix-ts>]
# Prints the path of the created .deb file.
set -euo pipefail

usage() {
    echo "usage: make-deb.sh --stage <dir> --version <X.Y.Z> --output <dir> [--arch amd64] [--epoch <unix-ts>]" >&2
    exit 2
}

stage=""
version=""
output=""
arch="amd64"
epoch=""

while [ $# -gt 0 ]; do
    case "$1" in
        --stage) [ $# -ge 2 ] || usage; stage=$2; shift 2 ;;
        --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
        --output) [ $# -ge 2 ] || usage; output=$2; shift 2 ;;
        --arch) [ $# -ge 2 ] || usage; arch=$2; shift 2 ;;
        --epoch) [ $# -ge 2 ] || usage; epoch=$2; shift 2 ;;
        *) usage ;;
    esac
done

[ -n "$stage" ] && [ -n "$version" ] && [ -n "$output" ] || usage

version_re='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$version" =~ $version_re ]] || { echo "error: version '$version' is not X.Y.Z" >&2; exit 2; }
[ "$arch" = "amd64" ] || { echo "error: unsupported architecture '$arch' (only amd64 is supported)" >&2; exit 2; }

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
    echo "error: make-deb.sh needs Linux." >&2
    exit 1
fi
if ! command -v dpkg-deb >/dev/null 2>&1; then
    echo "error: dpkg-deb is required to build .deb packages" >&2
    exit 1
fi

for bin in gesto gesto-agent gesto-settings gesto-update; do
    if [ ! -x "$stage/bin/$bin" ]; then
        echo "error: missing staged binary: $stage/bin/$bin" >&2
        exit 1
    fi
done
if [ ! -x "$stage/share/gesto/setup-permissions.sh" ]; then
    echo "error: missing staged script: $stage/share/gesto/setup-permissions.sh" >&2
    exit 1
fi
for notes in ReleaseNotes.md ReleaseNotes.en.md; do
    if [ ! -f "$stage/share/gesto/$notes" ]; then
        echo "error: missing staged file: $stage/share/gesto/$notes" >&2
        exit 1
    fi
done
extension="$stage/share/gesto/gnome-extension"
# shellcheck source=gnome-extension-files.sh
source "$(dirname -- "$0")/gnome-extension-files.sh"
for file in "${gnome_extension_files[@]}"; do
    if [ ! -f "$extension/$file" ]; then
        echo "error: missing staged file: $extension/$file" >&2
        exit 1
    fi
done

pkgroot=$(mktemp -d)
trap 'rm -rf "$pkgroot"' EXIT

mkdir -p -- \
    "$pkgroot/DEBIAN" \
    "$pkgroot/usr/bin" \
    "$pkgroot/usr/share/gesto/profiles" \
    "$pkgroot/usr/share/applications"

for bin in gesto gesto-agent gesto-settings gesto-update; do
    install -m 0755 -- "$stage/bin/$bin" "$pkgroot/usr/bin/$bin"
done

profile_count=0
for profile in "$stage"/share/gesto/profiles/*.json; do
    [ -f "$profile" ] || continue
    install -m 0644 -- "$profile" "$pkgroot/usr/share/gesto/profiles/$(basename -- "$profile")"
    profile_count=$((profile_count + 1))
done
if [ "$profile_count" -eq 0 ]; then
    echo "error: missing staged profiles in $stage/share/gesto/profiles/" >&2
    exit 1
fi

install -m 0755 -- "$stage/share/gesto/setup-permissions.sh" "$pkgroot/usr/share/gesto/setup-permissions.sh"
install -m 0644 -- "$stage/share/gesto/ReleaseNotes.md" "$pkgroot/usr/share/gesto/ReleaseNotes.md"
install -m 0644 -- "$stage/share/gesto/ReleaseNotes.en.md" "$pkgroot/usr/share/gesto/ReleaseNotes.en.md"
printf '%s\n' "$version" > "$pkgroot/usr/share/gesto/version"
chmod 0644 "$pkgroot/usr/share/gesto/version"
# The GNOME Shell extension, shipped but not switched on (Phase 20); never its tests.
while IFS= read -r -d '' file; do
    install -D -m 0644 -- "$extension/$file" "$pkgroot/usr/share/gesto/gnome-extension/${file#./}"
done < <(cd -- "$extension" && find . -type f ! -path './tests/*' -print0)

cat > "$pkgroot/usr/share/applications/gesto-settings.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Gesto Einstellungen
Exec="/usr/bin/gesto-settings"
Icon=input-mouse
Categories=Settings;
StartupWMClass=gesto-settings
EOF
chmod 0644 "$pkgroot/usr/share/applications/gesto-settings.desktop"

# The application menu entry "Gesto" starts the daemon (issue #252); same text as install-local.sh --print-daemon-launcher.
cat > "$pkgroot/usr/share/applications/gesto.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Gesto
Comment=Mausgesten in jeder App
Exec="/usr/bin/gesto"
Icon=input-mouse
Terminal=false
StartupNotify=false
Categories=Utility;
Keywords=Mausgesten;Gesten;Maus;
EOF
chmod 0644 "$pkgroot/usr/share/applications/gesto.desktop"

cat > "$pkgroot/DEBIAN/control" <<EOF
Package: gesto
Version: $version
Section: utils
Priority: optional
Architecture: $arch
Maintainer: Gesto Contributors <283554802+paulp143@users.noreply.github.com>
Homepage: https://github.com/paulp143/Gesto
Depends: libc6 (>= 2.35), libgtk-4-1 (>= 4.6), libxcb1, libxcb-xinput0, libx11-6, libxext6, libcairo2, libcurl4
Description: System-wide mouse gestures for Linux (X11 and Wayland)
 Draw a gesture with the mouse and trigger an action in any app.
EOF
chmod 0644 "$pkgroot/DEBIAN/control"

find "$pkgroot" -type d -exec chmod 0755 {} +
find "$pkgroot" -exec touch -h -d "@$epoch" {} +

mkdir -p -- "$output"
output=$(cd -- "$output" && pwd)
deb_path="$output/gesto_${version}_${arch}.deb"

export SOURCE_DATE_EPOCH="$epoch"
dpkg-deb -Zxz --build --root-owner-group "$pkgroot" "$deb_path" >/dev/null
echo "$deb_path"
