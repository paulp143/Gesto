#!/bin/bash
# Installs Gesto for the current user from an unpacked release archive (issue #211): the folder that holds this
# script also holds bin/ and share/. The install can then update itself (Settings, "Jetzt installieren").
#
# Usage: install-user.sh [--prefix <absolute-dir>] [--help]
#
# Copies bin/ and share/ to <prefix> (default: $HOME/.local/opt/gesto) in one step, replacing an earlier install in
# that folder, and adds "Gesto" and "Gesto Einstellungen" to the application menu. Never uses sudo: the one-time rights setup is
# a separate, explicit step (printed at the end). Refuses while Gesto runs and while the .deb is installed.
set -euo pipefail

usage() {
    echo "usage: $0 [--prefix <absolute-dir>] [--help]" >&2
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
# (issue #252). Mirrors print_daemon_launcher in install-local.sh (tested against it).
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

prefix="${HOME:-}/.local/opt/gesto"
while [ $# -gt 0 ]; do
    case "$1" in
        --help|-h)
            sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'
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
    echo "install-user.sh needs Linux." >&2
    exit 1
fi
if [[ "$prefix" != /* ]] || [[ "$prefix" == / ]]; then
    echo "HOME is not set; pass --prefix <absolute-dir>." >&2
    exit 64
fi
prefix="${prefix%/}"

source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
for required in bin/gesto bin/gesto-settings bin/gesto-agent bin/gesto-update share/gesto/version; do
    if [ ! -e "$source_dir/$required" ]; then
        echo "$source_dir/$required is missing: run this script from the unpacked release archive." >&2
        exit 1
    fi
done

# The .deb lives in /usr and is updated with apt. A second copy in the home folder would run next to it.
if command -v dpkg-query >/dev/null 2>&1 \
    && dpkg-query -W -f='${Status}' gesto 2>/dev/null | grep -q 'install ok installed'; then
    echo "Gesto ist als Paket installiert. Erst entfernen: sudo apt remove gesto" >&2
    exit 1
fi

# The update helper needs libcurl4 at run time.
if command -v ldd >/dev/null 2>&1 && { ldd "$source_dir/bin/gesto-update" 2>/dev/null || true; } | grep -q 'not found'; then
    echo "Eine Bibliothek fehlt (libcurl4). Installieren mit: sudo apt install libcurl4" >&2
    exit 1
fi

# The daemon needs libxcb-xinput for the trigger keys (issue #282).
if command -v ldd >/dev/null 2>&1 && { ldd "$source_dir/bin/gesto" 2>/dev/null || true; } | grep -q 'not found'; then
    echo "Eine Bibliothek fehlt (libxcb-xinput0). Installieren mit: sudo apt install libxcb-xinput0" >&2
    exit 1
fi

# A running Gesto holds the instance lock (the same file the daemon uses, see LinuxPaths.runtimeLockFile).
if [ -n "${XDG_RUNTIME_DIR:-}" ] && [[ "$XDG_RUNTIME_DIR" == /* ]]; then
    lock="$XDG_RUNTIME_DIR/gesto.lock"
else
    lock="${XDG_CONFIG_HOME:-${HOME:-}/.config}/gesto/gesto.lock"
fi
if [ -e "$lock" ]; then
    exec 9<"$lock"
    if ! flock -n 9; then
        echo "Gesto läuft noch. Erst beenden: pkill -x gesto" >&2
        exit 1
    fi
    exec 9<&-
fi

# Copy next to the target, so the final steps are renames on one file system.
parent=$(dirname -- "$prefix")
mkdir -p -- "$parent"

# The update replaces the whole prefix, so only a folder of its own may be the target: named gesto, holding only
# bin and share, and not writable for other users (the same rules as LinuxUpdateBlockerRules in GestoLinuxKit).
if [ "$(basename -- "$prefix")" != gesto ]; then
    echo "Der Zielordner muss \"gesto\" heißen: $prefix" >&2
    exit 1
fi
if [ -L "$prefix" ] || { [ -e "$prefix" ] && [ ! -d "$prefix" ]; }; then
    echo "Der Zielordner ist kein Ordner: $prefix. Nichts wurde verändert." >&2
    exit 1
fi
if [ -d "$prefix" ]; then
    while IFS= read -r entry; do
        case "$entry" in
            bin | share) ;;
            *)
                echo "Der Zielordner enthält andere Dateien als bin/ und share/ und wird nicht ersetzt: $prefix" >&2
                exit 1
                ;;
        esac
    done < <(find "$prefix" -mindepth 1 -maxdepth 1 -printf '%f\n')
fi
read -r parent_uid parent_gid parent_mode < <(stat -c '%u %g %a' -- "$parent")
if [ "$parent_uid" != "$(id -u)" ]; then
    echo "Der Ordner $parent gehört nicht dir. Nichts wurde verändert." >&2
    exit 1
fi
if (( (8#$parent_mode & 2) != 0 )) || { (( (8#$parent_mode & 020) != 0 )) && [ "$parent_gid" != "$(id -g)" ]; }; then
    echo "Der Ordner $parent ist für andere beschreibbar. Nichts wurde verändert." >&2
    exit 1
fi
work=$(mktemp -d "$parent/.gesto-install-XXXXXX")
cleanup() { rm -rf -- "$work"; }
trap cleanup EXIT
mkdir -p -- "$work/gesto"
cp -R -- "$source_dir/bin" "$source_dir/share" "$work/gesto/"
chmod 0755 "$work/gesto" "$work/gesto/bin" "$work/gesto/share"

if [ -e "$prefix" ]; then
    mv -- "$prefix" "$work/old"
    if ! mv -- "$work/gesto" "$prefix"; then
        mv -- "$work/old" "$prefix"
        echo "The install failed; the earlier install is back in place." >&2
        exit 1
    fi
else
    mv -- "$work/gesto" "$prefix"
fi
echo "installed $prefix"

applications="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$applications"
print_launcher "$prefix/bin/gesto-settings" > "$applications/gesto-settings.desktop.new"
mv -f "$applications/gesto-settings.desktop.new" "$applications/gesto-settings.desktop"
echo "installed $applications/gesto-settings.desktop"
# A random temporary name in the same folder: a planted symlink at a fixed name cannot redirect the write.
tmp_entry=$(mktemp "$applications/.gesto.desktop.XXXXXX")
if ! print_daemon_launcher "$prefix/bin/gesto" > "$tmp_entry"; then
    rm -f -- "$tmp_entry"
    exit 1
fi
chmod 0644 -- "$tmp_entry"
mv -f -- "$tmp_entry" "$applications/gesto.desktop"
echo "installed $applications/gesto.desktop"

echo
echo "Next: grant the input rights once (mice and /dev/uinput only, no keyboards):"
echo "  sudo $prefix/share/gesto/setup-permissions.sh"
echo "Then start Gesto from the application menu (Gesto) or:  $prefix/bin/gesto"
echo "To start Gesto at login, switch on \"Beim Anmelden starten\" in the settings window."
