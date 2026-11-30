#!/bin/bash
# One-time setup of Gesto's input rights on Linux (issue #171). Run as root (pkexec or sudo).
#
# Installs a udev rule that gives the logged-in user (systemd-logind "uaccess") read access to mice
# and write access to /dev/uinput. Keyboards, touchpads and devices with keys stay closed, so Gesto
# can never read what is typed. No "input" group, no change to user accounts.
#
# Note: the grant on /dev/uinput covers the whole login session. Any program running as that user can
# create a virtual keyboard through it and send keys to other applications, not only Gesto. That is
# inherent to injecting shortcuts through uinput; the settings window says so before this script runs.
#
# Usage: setup-permissions.sh             install the rule (root)
#        setup-permissions.sh --uninstall remove it again and drop the granted rights at once (root)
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

# is_covered_by_rule <node>: `true` for the nodes the rule grants: a mouse without the key, keyboard
# and touchpad flags. Mirrors the conditions of the rule in print_rule.
is_covered_by_rule() {
    local properties
    properties=$(udevadm info --query=property --name="$1" 2>/dev/null) || return 1
    grep -qx 'ID_INPUT_MOUSE=1' <<< "$properties" || return 1
    if grep -Eqx 'ID_INPUT_(KEY|KEYBOARD|TOUCHPAD)=1' <<< "$properties"; then
        return 1
    fi
    return 0
}

# drop_rights: removing the rule stops new grants, but the ACLs systemd-logind already set stay until
# the user logs out. Clear them on exactly the nodes the rule covered, so the rights are gone at once.
# `setfacl -b` removes every extra entry of a node; a legitimate uaccess entry of another rule on the
# same node returns at the next login. Run after the udev trigger so nothing sets the ACL again.
# A process that already opened a device keeps it until it ends (permissions are checked on open).
drop_rights() {
    if ! command -v setfacl > /dev/null 2>&1; then
        echo "setfacl is missing (package acl): log out and in again to drop the existing rights" >&2
        return 0
    fi
    local node count=0
    if [ -e /dev/uinput ]; then
        setfacl -b /dev/uinput
        count=$((count + 1))
    fi
    for node in /dev/input/event*; do
        [ -e "$node" ] || continue
        if is_covered_by_rule "$node"; then
            setfacl -b "$node"
            count=$((count + 1))
        fi
    done
    echo "dropped the granted rights on $count device nodes (a running Gesto keeps its open devices until it restarts)" >&2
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
        drop_rights
        echo "removed $rule_path" >&2
        ;;
    *)
        usage
        exit 64
        ;;
esac
