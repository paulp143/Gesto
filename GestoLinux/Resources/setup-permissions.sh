#!/bin/bash
# One-time setup of Gesto's input rights on Linux (issue #171). Run as root (pkexec or sudo).
#
# Installs a udev rule that gives the logged-in user (systemd-logind "uaccess") read access to mice
# and write access to /dev/uinput. Keyboards, touchpads and devices with keys stay closed, so Gesto
# can never read what is typed. No "input" group, no change to user accounts.
#
# Usage: setup-permissions.sh             install the rule (root)
#        setup-permissions.sh --uninstall remove it again (root)
#        setup-permissions.sh --print-rule print the rule (no root needed)
#
# Only fixed paths are written; no environment variable or user file is read.
set -euo pipefail
umask 022
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH

rule_path=/etc/udev/rules.d/70-gesto.rules
module_path=/etc/modules-load.d/gesto-uinput.conf

print_rule() {
    cat <<'EOF'
# Gesto (issue #171): the logged-in user may read mice and write /dev/uinput. Keyboards stay closed.
SUBSYSTEM=="input", KERNEL=="event[0-9]*", ENV{ID_INPUT_MOUSE}=="1", ENV{ID_INPUT_KEY}!="1", ENV{ID_INPUT_KEYBOARD}!="1", ENV{ID_INPUT_TOUCHPAD}!="1", TAG+="uaccess"
KERNEL=="uinput", SUBSYSTEM=="misc", OPTIONS+="static_node=uinput", TAG+="uaccess"
EOF
}

usage() {
    echo "usage: $0 [--uninstall | --print-rule]" >&2
}

require_root() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "setup-permissions.sh must run as root (pkexec or sudo)." >&2
        exit 77
    fi
}

# write_file <path> <content-producing function>: atomic replace with mode 0644.
write_file() {
    local target=$1 producer=$2 temporary
    temporary=$(mktemp "$(dirname "$target")/.$(basename "$target").XXXXXX")
    "$producer" > "$temporary"
    chmod 0644 "$temporary"
    mv -f "$temporary" "$target"
}

module_config() {
    echo uinput
}

reload_udev() {
    udevadm control --reload-rules
    udevadm trigger --action=change --subsystem-match=input --subsystem-match=misc
    udevadm settle --timeout=10
}

case "$#:${1:-}" in
    1:--print-rule)
        print_rule
        ;;
    0:)
        require_root
        if [ ! -e /dev/uinput ]; then
            modprobe uinput
            write_file "$module_path" module_config
            echo "loaded the uinput module and enabled it at boot" >&2
        fi
        write_file "$rule_path" print_rule
        reload_udev
        echo "installed $rule_path; Gesto picks up the new rights by itself" >&2
        ;;
    1:--uninstall)
        require_root
        rm -f "$rule_path" "$module_path"
        reload_udev
        echo "removed $rule_path; log out and in again to drop the existing rights" >&2
        ;;
    *)
        usage
        exit 64
        ;;
esac
