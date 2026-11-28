#!/bin/bash
# Installs Gesto for the current user on a Linux machine (issues #167–#172, before packaging #173).
#
# Usage: install-local.sh [--skip-build] [--prefix <absolute-dir>] [--help]
#
# Builds the release binaries and copies them to <prefix>/bin, the app profiles and the permission
# setup script to <prefix>/share/gesto. Default prefix: $HOME/.local/opt/gesto. Never uses sudo:
# the one-time rights setup is a separate, explicit step (printed at the end).
set -euo pipefail

usage() {
    echo "usage: $0 [--skip-build] [--prefix <absolute-dir>] [--help]" >&2
}

skip_build=0
prefix="${HOME:-}/.local/opt/gesto"
while [ $# -gt 0 ]; do
    case "$1" in
        --help|-h)
            sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        --skip-build)
            skip_build=1
            ;;
        --prefix)
            if [ $# -lt 2 ] || [[ "$2" != /* ]]; then
                echo "--prefix needs an absolute directory" >&2
                usage
                exit 64
            fi
            prefix="$2"
            shift
            ;;
        *)
            echo "unknown argument: $1" >&2
            usage
            exit 64
            ;;
    esac
    shift
done

if [ "$(uname -s)" != "Linux" ]; then
    echo "install-local.sh needs Linux." >&2
    exit 1
fi
if [[ "$prefix" != /* ]]; then
    echo "HOME is not set; pass --prefix <absolute-dir>." >&2
    exit 64
fi

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
package="$repo/GestoLinux"
desktop="$package/Desktop"

if [ "$skip_build" -eq 0 ]; then
    swift build -c release --package-path "$package"
    if pkg-config --exists gtk4-x11 2>/dev/null; then
        swift build -c release --package-path "$desktop"
    else
        echo "libgtk-4-dev is missing: building the daemon only (no tray, HUD or settings window)." >&2
    fi
fi

# install_binary <source> <name>: replaces a possibly running binary through a rename.
install_binary() {
    install -m 0755 "$1" "$prefix/bin/$2.new"
    mv -f "$prefix/bin/$2.new" "$prefix/bin/$2"
    echo "installed $prefix/bin/$2"
}

mkdir -p "$prefix/bin" "$prefix/share/gesto/profiles"

if [ ! -x "$package/.build/release/gesto" ]; then
    echo "$package/.build/release/gesto is missing; run without --skip-build." >&2
    exit 1
fi
install_binary "$package/.build/release/gesto" gesto
for name in gesto-agent gesto-settings; do
    if [ -x "$desktop/.build/release/$name" ]; then
        install_binary "$desktop/.build/release/$name" "$name"
    else
        echo "skipped $name (not built)"
    fi
done

cp "$package"/Resources/profiles/*.json "$prefix/share/gesto/profiles/"
install -m 0755 "$package/Resources/setup-permissions.sh" "$prefix/share/gesto/setup-permissions.sh"
echo "installed the profiles and the permission setup script in $prefix/share/gesto"

echo
echo "Next: grant the input rights once (mice and /dev/uinput only, no keyboards):"
echo "  sudo $prefix/share/gesto/setup-permissions.sh"
echo "Then start Gesto:  $prefix/bin/gesto"
