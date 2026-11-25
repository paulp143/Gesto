#!/bin/bash
# The eight gestures of the website try-out (docs/site.js, GESTURES) must be bound to the matching action in
# GestoCore's global defaults (ActionMap.swift), so the page does not describe something the app no longer does.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

site_js="$scripts_dir/../docs/site.js"
action_map="$scripts_dir/../GestoCore/Sources/GestoCore/ActionMap.swift"

# gesture key on the page -> Swift action it must be bound to, and a word the page text must contain.
expected="L back Back
R forward Forward
UL undo Undo
UR redo Redo
DR closeWindow Close window
UD openSettings settings
D openAppMenu app menu
UDUL quitApp Quit"

# swift_gesture <key>: UDUL -> Gesture(.up, .down, .up, .left)
swift_gesture() {
    local key=$1 out="" i c
    for ((i = 0; i < ${#key}; i++)); do
        c=${key:i:1}
        case "$c" in
        L) c=left ;;
        R) c=right ;;
        U) c=up ;;
        D) c=down ;;
        esac
        out+="${out:+, }.$c"
    done
    echo "Gesture($out)"
}

defaults=$(sed -n '/static let globalDefaults/,/^    )/p' "$action_map")
if [ -z "$defaults" ]; then
    echo "FAIL: could not read globalDefaults from ActionMap.swift"
    exit 1
fi

page_keys=$(sed -n '/var GESTURES = {/,/};/p' "$site_js" | sed -n "s/^ *\([A-Z]*\): '.*/\1/p" | sort | tr '\n' ' ')
expected_keys=$(echo "$expected" | awk '{print $1}' | sort | tr '\n' ' ')
if [ "$page_keys" != "$expected_keys" ]; then
    echo "FAIL: the try-out gestures ($page_keys) differ from the checked list ($expected_keys)"
    failures=$((failures + 1))
fi

while read -r key action word; do
    line="$(swift_gesture "$key"): .$action,"
    if ! printf '%s\n' "$defaults" | grep -F -q -- "$line"; then
        echo "FAIL: ActionMap.globalDefaults has no '$line'"
        failures=$((failures + 1))
    fi
    page_line=$(sed -n '/var GESTURES = {/,/};/p' "$site_js" | grep -E "^ *$key: '")
    if ! printf '%s\n' "$page_line" | grep -F -q -- "$word"; then
        echo "FAIL: the try-out text for $key does not mention '$word': $page_line"
        failures=$((failures + 1))
    fi
done <<<"$expected"

finish
