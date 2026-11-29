#!/bin/bash
# Builds GestoLinux and GestoLinux/Desktop in release mode with a static Swift stdlib and stages the
# binaries, profiles and permission script into an output directory (issue #173).
# Usage: build-linux.sh --output <dir> [--skip-build]
#        build-linux.sh --check-ldd          (reads ldd output from stdin; fails on Swift runtime refs)
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/../.." && pwd)

usage() {
    echo "usage: build-linux.sh --output <dir> [--skip-build]" >&2
    exit 2
}

check_ldd_stream() {
    local matches
    matches=$(grep -E '/usr/lib/swift|/swift/linux/|libswift[^[:space:]]*\.so' || true)
    if [ -n "$matches" ]; then
        echo "error: binary links dynamically against Swift runtime libraries:" >&2
        printf '%s\n' "$matches" >&2
        return 1
    fi
    return 0
}

output=""
skip_build=0
check_ldd_only=0
while [ $# -gt 0 ]; do
    case "$1" in
        --output) [ $# -ge 2 ] || usage; output=$2; shift 2 ;;
        --skip-build) skip_build=1; shift ;;
        --check-ldd) check_ldd_only=1; shift ;;
        *) usage ;;
    esac
done

if [ "$check_ldd_only" -eq 1 ]; then
    check_ldd_stream
    exit $?
fi

[ -n "$output" ] || usage

if [ "$(uname -s)" != "Linux" ]; then
    echo "error: build-linux.sh needs Linux." >&2
    exit 1
fi

package_dir="$repo_root/GestoLinux"
desktop_dir="$package_dir/Desktop"

if [ "$skip_build" -eq 0 ]; then
    if ! command -v pkg-config >/dev/null 2>&1 || ! pkg-config --exists gtk4-x11; then
        echo "error: libgtk-4-dev (gtk4-x11) is required to build the Linux release." >&2
        exit 1
    fi
    swift build -c release --static-swift-stdlib --package-path "$package_dir" -Xswiftc -warnings-as-errors
    swift build -c release --static-swift-stdlib --package-path "$desktop_dir" -Xswiftc -warnings-as-errors
fi

daemon_bin="$package_dir/.build/release/gesto"
agent_bin="$desktop_dir/.build/release/gesto-agent"
settings_bin="$desktop_dir/.build/release/gesto-settings"

for bin in "$daemon_bin" "$agent_bin" "$settings_bin"; do
    if [ ! -x "$bin" ]; then
        echo "error: missing built binary: $bin" >&2
        exit 1
    fi
    if ! ldd "$bin" | check_ldd_stream; then
        echo "error: $bin is not self-contained (static Swift stdlib check failed)" >&2
        exit 1
    fi
done

mkdir -p "$output/bin" "$output/share/gesto/profiles"
output=$(cd "$output" && pwd)

install -m 0755 "$daemon_bin" "$output/bin/gesto"
install -m 0755 "$agent_bin" "$output/bin/gesto-agent"
install -m 0755 "$settings_bin" "$output/bin/gesto-settings"

for profile in "$package_dir"/Resources/profiles/*.json; do
    [ -f "$profile" ] || continue
    install -m 0644 "$profile" "$output/share/gesto/profiles/$(basename "$profile")"
done
install -m 0755 "$package_dir/Resources/setup-permissions.sh" "$output/share/gesto/setup-permissions.sh"

echo "$output"
