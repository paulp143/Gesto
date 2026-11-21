#!/bin/bash
# Tests for scripts/release/check-designated-requirement.sh (issue #129).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

check="$scripts_dir/release/check-designated-requirement.sh"

# sign_with_requirement <app> <identifier>: ad-hoc signs with a fixed designated requirement, the same
# way a stable certificate keeps it constant between two builds.
sign_with_requirement() {
    codesign --force --sign - --requirements "=designated => identifier \"$2\"" "$1" >/dev/null 2>&1
}

app_a=$(make_fake_app "$TEST_TMP" A com.gesto.test)
app_b=$(make_fake_app "$TEST_TMP" B com.gesto.test)
app_c=$(make_fake_app "$TEST_TMP" C com.gesto.other)
app_d=$(make_fake_app "$TEST_TMP" D com.gesto.test)
sign_with_requirement "$app_a" com.gesto.test
sign_with_requirement "$app_b" com.gesto.test
sign_with_requirement "$app_c" com.gesto.other
# D keeps the default ad-hoc requirement, which is a cdhash and changes with every build.
codesign --force --sign - "$app_d" >/dev/null 2>&1

# Same requirement in two builds.
assert_exit 0 "$check" "$app_a" "$app_b"
assert_output_contains "match"

# Different requirement.
assert_exit 1 "$check" "$app_a" "$app_c"
assert_output_contains "differ"

# A cdhash requirement would not survive an update.
assert_exit 1 "$check" "$app_a" "$app_d"
assert_output_contains "ad-hoc"

# Unsigned app.
app_e=$(make_fake_app "$TEST_TMP" E com.gesto.test)
codesign --remove-signature "$app_e" >/dev/null 2>&1
assert_exit 1 "$check" "$app_a" "$app_e"
assert_output_contains "not signed"

# The message names an unsigned app with a colon in its path completely.
mkdir -p "$TEST_TMP/odd:dir"
app_f=$(make_fake_app "$TEST_TMP/odd:dir" F com.gesto.test)
codesign --remove-signature "$app_f" >/dev/null 2>&1
assert_exit 1 "$check" "$app_a" "$app_f"
assert_output_contains "odd:dir/F.app is not signed"

# Usage errors.
assert_exit 2 "$check" "$app_a"
assert_exit 2 "$check"
assert_exit 2 "$check" "$app_a" "$TEST_TMP/missing.app"

finish
