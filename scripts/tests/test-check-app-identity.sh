#!/bin/bash
# Tests for scripts/release/check-app-identity.sh (issue #141).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

check="$scripts_dir/release/check-app-identity.sh"
plist_buddy=/usr/libexec/PlistBuddy

# make_app <name> <id> <name-key> <display-name> <icon>: a fake app with the identity keys set.
# An empty value leaves the key out.
make_app() {
    local app
    app=$(make_fake_app "$TEST_TMP" "$1" "$2")
    [ -z "$3" ] || "$plist_buddy" -c "Add :CFBundleName string $3" "$app/Contents/Info.plist"
    [ -z "$4" ] || "$plist_buddy" -c "Add :CFBundleDisplayName string $4" "$app/Contents/Info.plist"
    [ -z "$5" ] || "$plist_buddy" -c "Add :CFBundleIconName string $5" "$app/Contents/Info.plist"
    echo "$app"
}

# Everything matches.
app=$(make_app ok com.gesto.app.debug "Gesto Debug" "Gesto Debug" AppIcon-Debug)
assert_exit 0 "$check" --identifier com.gesto.app.debug --name "Gesto Debug" --icon AppIcon-Debug "$app"
assert_output_contains "ok:"

# Each key is checked on its own and named in the output.
app=$(make_app wrong-id com.gesto.app "Gesto Debug" "Gesto Debug" AppIcon-Debug)
assert_exit 1 "$check" --identifier com.gesto.app.debug --name "Gesto Debug" --icon AppIcon-Debug "$app"
assert_output_contains "CFBundleIdentifier"

app=$(make_app wrong-name com.gesto.app.debug "Gesto" "Gesto Debug" AppIcon-Debug)
assert_exit 1 "$check" --identifier com.gesto.app.debug --name "Gesto Debug" --icon AppIcon-Debug "$app"
assert_output_contains "CFBundleName"

app=$(make_app wrong-display com.gesto.app.debug "Gesto Debug" "Gesto" AppIcon-Debug)
assert_exit 1 "$check" --identifier com.gesto.app.debug --name "Gesto Debug" --icon AppIcon-Debug "$app"
assert_output_contains "CFBundleDisplayName"

app=$(make_app wrong-icon com.gesto.app.debug "Gesto Debug" "Gesto Debug" AppIcon)
assert_exit 1 "$check" --identifier com.gesto.app.debug --name "Gesto Debug" --icon AppIcon-Debug "$app"
assert_output_contains "CFBundleIconName"

# All mismatches are reported, not only the first.
app=$(make_app all-wrong com.gesto.app Gesto Gesto AppIcon)
assert_exit 1 "$check" --identifier com.gesto.app.debug --name "Gesto Debug" --icon AppIcon-Debug "$app"
assert_output_contains "CFBundleIdentifier"
assert_output_contains "CFBundleIconName"

# A missing key counts as a mismatch.
app=$(make_app no-icon com.gesto.app.debug "Gesto Debug" "Gesto Debug" "")
assert_exit 1 "$check" --identifier com.gesto.app.debug --name "Gesto Debug" --icon AppIcon-Debug "$app"
assert_output_contains "<missing>"

# The release identity passes as well.
app=$(make_app release com.gesto.app Gesto Gesto AppIcon)
assert_exit 0 "$check" --identifier com.gesto.app --name Gesto --icon AppIcon "$app"

# --forbid-icon: the asset catalog must not contain the named icon set (the Debug icon in Release).
app=$(make_app car-clean com.gesto.app Gesto Gesto AppIcon)
mkdir -p "$app/Contents/Resources"
printf '%s\n' AppIcon > "$app/Contents/Resources/Assets.car"
assert_exit 0 "$check" --identifier com.gesto.app --name Gesto --icon AppIcon --forbid-icon AppIcon-Debug "$app"

app=$(make_app car-leak com.gesto.app Gesto Gesto AppIcon)
mkdir -p "$app/Contents/Resources"
printf '%s\n' AppIcon AppIcon-Debug > "$app/Contents/Resources/Assets.car"
assert_exit 1 "$check" --identifier com.gesto.app --name Gesto --icon AppIcon --forbid-icon AppIcon-Debug "$app"
assert_output_contains "AppIcon-Debug"

# An app without an asset catalog has nothing to leak.
app=$(make_app no-car com.gesto.app Gesto Gesto AppIcon)
assert_exit 0 "$check" --identifier com.gesto.app --name Gesto --icon AppIcon --forbid-icon AppIcon-Debug "$app"

# Usage errors.
assert_exit 2 "$check"
assert_exit 2 "$check" --identifier
assert_exit 2 "$check" --identifier com.gesto.app --name Gesto --icon AppIcon --forbid-icon "$app"
assert_exit 2 "$check" --bogus x --identifier a --name b --icon c "$app"
assert_exit 2 "$check" --identifier com.gesto.app --name Gesto --icon AppIcon "$app" "$app"
assert_exit 2 "$check" --identifier com.gesto.app --name Gesto --icon AppIcon "$TEST_TMP/missing.app"

finish
