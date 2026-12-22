#!/bin/bash
# Installs Gesto for the current user on a Linux machine (issues #167–#172, before packaging #173).
#
# Usage: install-local.sh [--skip-build] [--prefix <absolute-dir>] [--help]
#        install-local.sh --print-launcher <absolute-path-of-gesto-settings>
#        install-local.sh --print-daemon-launcher <absolute-path-of-gesto>
#
# Builds the release binaries and copies them to <prefix>/bin, the app profiles, the permission setup script and the
# GNOME Shell extension (not switched on) to <prefix>/share/gesto, and adds the Gesto entries to the application menu.
# Default prefix: $HOME/.local/opt/gesto. Never uses sudo: the one-time rights setup is a separate,
# explicit step (printed at the end). --print-launcher and --print-daemon-launcher only print the menu entry
# for that path.
set -euo pipefail

usage() {
    echo "usage: $0 [--skip-build] [--prefix <absolute-dir>] [--help]" >&2
    echo "       $0 --print-launcher <absolute-path-of-gesto-settings>" >&2
    echo "       $0 --print-daemon-launcher <absolute-path-of-gesto>" >&2
}

# exec_value <absolute-path>: the path as one quoted Exec argument of a Desktop Entry. Inside the double
# quotes ", `, $ and \ get a backslash; the value is a string, so every backslash is escaped once more;
# % starts a field code and is doubled. Mirrors DesktopEntry.execValue in GestoLinuxKit (tested against it).
exec_value() {
    local path=$1 result="" character index backslash=$'\\'
    for ((index = 0; index < ${#path}; index++)); do
        character=${path:index:1}
        case $character in
            "$backslash") result+="$backslash$backslash$backslash$backslash" ;;
            '"' | '`' | '$') result+="$backslash$backslash$character" ;;
            '%') result+='%%' ;;
            *) result+=$character ;;
        esac
    done
    printf '"%s"' "$result"
}

# print_launcher <absolute-path-of-gesto-settings>: the application menu entry of the settings window.
# StartupWMClass is the window class the settings window sets, so the shell groups it under this entry.
print_launcher() {
    if [[ "$1" != /* ]] || [[ "$1" == *[[:cntrl:]]* ]]; then
        echo "the path must be absolute and free of control characters" >&2
        exit 64
    fi
    cat <<LAUNCHER
[Desktop Entry]
Type=Application
Name=Gesto Einstellungen
Exec=$(exec_value "$1")
Icon=input-mouse
Categories=Settings;
StartupWMClass=gesto-settings
LAUNCHER
}

# print_daemon_launcher <absolute-path-of-gesto>: the application menu entry "Gesto" that starts the daemon
# (issue #252). Mirrors DesktopEntry.daemonLauncher in GestoLinuxKit; no StartupWMClass, the daemon has no window.
print_daemon_launcher() {
    if [[ "$1" != /* ]] || [[ "$1" == *[[:cntrl:]]* ]]; then
        echo "the path must be absolute and free of control characters" >&2
        exit 64
    fi
    cat <<LAUNCHER
[Desktop Entry]
Type=Application
Name=Gesto
Comment=Mausgesten in jeder App
Exec=$(exec_value "$1")
Icon=input-mouse
Terminal=false
StartupNotify=false
Categories=Utility;
Keywords=Mausgesten;Gesten;Maus;
LAUNCHER
}

skip_build=0
prefix="${HOME:-}/.local/opt/gesto"
while [ $# -gt 0 ]; do
    case "$1" in
        --help|-h)
            sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        --skip-build)
            skip_build=1
            ;;
        --print-launcher)
            if [ $# -lt 2 ]; then
                usage
                exit 64
            fi
            print_launcher "$2"
            exit 0
            ;;
        --print-daemon-launcher)
            if [ $# -lt 2 ]; then
                usage
                exit 64
            fi
            print_daemon_launcher "$2"
            exit 0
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
# The update helper is built with the daemon's package; it needs libcurl4 at run time.
if [ -x "$package/.build/release/gesto-update" ]; then
    install_binary "$package/.build/release/gesto-update" gesto-update
else
    echo "skipped gesto-update (not built)"
fi
for name in gesto-agent gesto-settings; do
    if [ -x "$desktop/.build/release/$name" ]; then
        install_binary "$desktop/.build/release/$name" "$name"
    else
        echo "skipped $name (not built)"
    fi
done

# The menu entry of the daemon (issue #252) is written whenever the daemon is installed.
applications="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$applications"
# A random temporary name in the same folder: a planted symlink at a fixed name cannot redirect the write.
tmp_entry=$(mktemp "$applications/.gesto.desktop.XXXXXX")
if ! print_daemon_launcher "$prefix/bin/gesto" > "$tmp_entry"; then
    rm -f -- "$tmp_entry"
    exit 1
fi
chmod 0644 -- "$tmp_entry"
mv -f -- "$tmp_entry" "$applications/gesto.desktop"
echo "installed $applications/gesto.desktop"

if [ -x "$prefix/bin/gesto-settings" ]; then
    print_launcher "$prefix/bin/gesto-settings" > "$applications/gesto-settings.desktop.new"
    mv -f "$applications/gesto-settings.desktop.new" "$applications/gesto-settings.desktop"
    echo "installed $applications/gesto-settings.desktop"
fi

# A build from source is not a release: it carries no version and no update key, so it never replaces itself with
# a release. Files of an earlier release install in the same prefix are removed for the same reason.
rm -f "$prefix/share/gesto/version" "$prefix/share/gesto/update-key.gpg"
cp "$package"/Resources/profiles/*.json "$prefix/share/gesto/profiles/"
install -m 0755 "$package/Resources/setup-permissions.sh" "$prefix/share/gesto/setup-permissions.sh"
install -m 0644 "$repo/ReleaseNotes.md" "$prefix/share/gesto/ReleaseNotes.md"
install -m 0644 "$repo/ReleaseNotes.en.md" "$prefix/share/gesto/ReleaseNotes.en.md"
# The GNOME Shell extension without its tests. The folder is replaced, so no file of an earlier version stays behind.
extension="$prefix/share/gesto/gnome-extension"
rm -rf -- "${extension:?}"
while IFS= read -r -d '' file; do
    install -D -m 0644 -- "$package/GnomeExtension/$file" "$extension/${file#./}"
done < <(cd -- "$package/GnomeExtension" && find . -type f ! -path './tests/*' -print0)
# A source build has no release version, so its version-name is a checksum over the extension's files: it changes
# with the content and only then, which is when the daemon renews the user's copy. GNOME allows letters, digits,
# spaces and periods, at most 16 characters.
if [ "$(head -n 1 -- "$extension/metadata.json")" != "{" ] || grep -q '"version-name"' "$extension/metadata.json"; then
    echo "error: metadata.json must start with a line holding only '{' and name no version-name" >&2
    exit 1
fi
checksum=$(cd -- "$extension" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum)
sed -i "1a\\    \"version-name\": \"dev.${checksum:0:12}\"," "$extension/metadata.json"
echo "installed the profiles, the permission setup script and the GNOME Shell extension in $prefix/share/gesto"

echo
echo "Next: grant the input rights once (mice and /dev/uinput only, no keyboards):"
echo "  sudo $prefix/share/gesto/setup-permissions.sh"
echo "Then start Gesto:  $prefix/bin/gesto"
