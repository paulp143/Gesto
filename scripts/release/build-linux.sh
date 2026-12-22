#!/bin/bash
# Builds GestoLinux and GestoLinux/Desktop in release mode with a static Swift stdlib and stages the
# stripped binaries, profiles, version file and permission script into an output directory (issue #173).
# Usage: build-linux.sh --output <dir> [--version <X.Y.Z>] [--skip-build]
#        build-linux.sh --check-ldd          (reads ldd output from stdin; fails on Swift or missing libs)
#        build-linux.sh --check-no-curl      (reads ldd output from stdin; fails if libcurl is linked)
# Only gesto-update (the opt-in update helper, issue #207) may link libcurl; the daemon, the agent and the
# settings window must not, so a switched-off setting leaves no network code in their address space.
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "$0")/../.." && pwd)

usage() {
    echo "usage: build-linux.sh --output <dir> [--version <X.Y.Z>] [--skip-build]" >&2
    echo "       build-linux.sh --check-ldd" >&2
    echo "       build-linux.sh --check-no-curl" >&2
    exit 2
}

check_ldd_stream() {
    local matches
    matches=$(grep -E '=>[[:space:]]*not found|/usr/lib/swift|/swift/linux/|lib(swift|Foundation|BlocksRuntime|dispatch|_FoundationICU)[^[:space:]]*\.so' || true)
    if [ -n "$matches" ]; then
        echo "error: binary has missing or dynamic Swift runtime libraries:" >&2
        printf '%s\n' "$matches" >&2
        return 1
    fi
    return 0
}

check_no_curl_stream() {
    local matches
    matches=$(grep -E 'libcurl[^[:space:]]*\.so' || true)
    if [ -n "$matches" ]; then
        echo "error: binary links libcurl, which only gesto-update may do:" >&2
        printf '%s\n' "$matches" >&2
        return 1
    fi
    return 0
}

output=""
version=""
skip_build=0
check_ldd_only=0
check_no_curl_only=0
while [ $# -gt 0 ]; do
    case "$1" in
        --output) [ $# -ge 2 ] || usage; output=$2; shift 2 ;;
        --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
        --skip-build) skip_build=1; shift ;;
        --check-ldd) check_ldd_only=1; shift ;;
        --check-no-curl) check_no_curl_only=1; shift ;;
        *) usage ;;
    esac
done

if [ "$check_ldd_only" -eq 1 ]; then
    check_ldd_stream
    exit $?
fi

if [ "$check_no_curl_only" -eq 1 ]; then
    check_no_curl_stream
    exit $?
fi

[ -n "$output" ] || usage
if [ -n "$version" ]; then
    version_re='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
    [[ "$version" =~ $version_re ]] || { echo "error: version '$version' is not X.Y.Z" >&2; exit 2; }
fi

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
update_bin="$package_dir/.build/release/gesto-update"

for bin in "$daemon_bin" "$agent_bin" "$settings_bin" "$update_bin"; do
    if [ ! -x "$bin" ]; then
        echo "error: missing built binary: $bin" >&2
        exit 1
    fi
    if ! ldd -- "$bin" | check_ldd_stream; then
        echo "error: $bin is not self-contained (static Swift stdlib check failed)" >&2
        exit 1
    fi
done
for bin in "$daemon_bin" "$agent_bin" "$settings_bin"; do
    if ! ldd -- "$bin" | check_no_curl_stream; then
        echo "error: $bin must not link libcurl" >&2
        exit 1
    fi
done

mkdir -p -- "$output"
output=$(cd -- "$output" && pwd)
rm -rf -- "${output:?}/bin" "${output:?}/share/gesto"
mkdir -p -- "$output/bin" "$output/share/gesto/profiles"

install -m 0755 -- "$daemon_bin" "$output/bin/gesto"
install -m 0755 -- "$agent_bin" "$output/bin/gesto-agent"
install -m 0755 -- "$settings_bin" "$output/bin/gesto-settings"
install -m 0755 -- "$update_bin" "$output/bin/gesto-update"

if command -v strip >/dev/null 2>&1; then
    strip --strip-unneeded -- "$output/bin/gesto" "$output/bin/gesto-agent" "$output/bin/gesto-settings" "$output/bin/gesto-update"
fi

profile_count=0
for profile in "$package_dir"/Resources/profiles/*.json; do
    [ -f "$profile" ] || continue
    install -m 0644 -- "$profile" "$output/share/gesto/profiles/$(basename -- "$profile")"
    profile_count=$((profile_count + 1))
done
if [ "$profile_count" -eq 0 ]; then
    echo "error: no profiles found in $package_dir/Resources/profiles/" >&2
    exit 1
fi

install -m 0755 -- "$package_dir/Resources/setup-permissions.sh" "$output/share/gesto/setup-permissions.sh"
# The release notes (issues #243, #266) ship in the archive and the .deb in both languages; gesto-settings reads the
# one that matches the UI language from here.
for notes in ReleaseNotes.md ReleaseNotes.en.md; do
    [ -f "$repo_root/$notes" ] || { echo "error: missing $repo_root/$notes" >&2; exit 1; }
    install -m 0644 -- "$repo_root/$notes" "$output/share/gesto/$notes"
done
# The public key that verifies Linux updates (issue #209) ships only when the maintainer has put it into the repo.
# Without it the staged install has no key, so it can still be installed and run but never installs an update by
# itself: the update helper refuses a package that it cannot verify.
if [ -f "$package_dir/Resources/update-key.gpg" ]; then
    install -m 0644 -- "$package_dir/Resources/update-key.gpg" "$output/share/gesto/update-key.gpg"
fi
# The fingerprint of that key: the update accepts a signature only by the pinned key, not by any key in the keyring.
if [ -f "$repo_root/scripts/release/linux-signing-key.fingerprint" ]; then
    install -m 0644 -- "$repo_root/scripts/release/linux-signing-key.fingerprint" "$output/share/gesto/update-key.fingerprint"
fi
if [ -n "$version" ]; then
    printf '%s\n' "$version" > "$output/share/gesto/version"
    chmod 0644 "$output/share/gesto/version"
fi

# The GNOME Shell extension ships with every install but is not switched on (Phase 20). Its folder is not named after
# the UUID: the update helper refuses an "@" in an archive path. Its tests do not ship.
extension_source="$package_dir/GnomeExtension"
extension="$output/share/gesto/gnome-extension"
# shellcheck source=gnome-extension-files.sh
source "$repo_root/scripts/release/gnome-extension-files.sh"
for file in "${gnome_extension_files[@]}"; do
    [ -f "$extension_source/$file" ] || { echo "error: missing $extension_source/$file" >&2; exit 1; }
done
while IFS= read -r -d '' file; do
    install -D -m 0644 -- "$extension_source/$file" "$extension/${file#./}"
done < <(cd -- "$extension_source" && find . -type f ! -path './tests/*' -print0)
find "$extension" -type d -exec chmod 0755 {} +
# A release names its version in metadata.json, where the extension reads what it tells the daemon.
if [ -n "$version" ]; then
    if [ "$(head -n 1 -- "$extension/metadata.json")" != "{" ] || grep -q '"version-name"' "$extension/metadata.json"; then
        echo "error: metadata.json must start with a line holding only '{' and name no version-name" >&2
        exit 1
    fi
    sed -i "1a\\    \"version-name\": \"$version\"," "$extension/metadata.json"
fi

echo "$output"
