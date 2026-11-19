#!/bin/bash
# Tests for scripts/release/publish-draft.sh (issue #130). No network: every case fails or stops
# before the script would call gh.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

publish="$scripts_dir/release/publish-draft.sh"

# A fake gh in front of the real one: if the script reaches gh, it leaves a marker and fails loudly,
# so that a test can never create a real release.
mkdir -p "$TEST_TMP/fakebin"
printf '#!/bin/bash\necho "gh was called: $*" >> "%s/gh-called"\nexit 99\n' "$TEST_TMP" > "$TEST_TMP/fakebin/gh"
chmod +x "$TEST_TMP/fakebin/gh"
export PATH="$TEST_TMP/fakebin:$PATH"

dist="$TEST_TMP/dist"
mkdir -p "$dist"

# An invalid tag is a usage error; so are missing options.
assert_exit 2 "$publish" --tag 1.0.0 --dir "$dist"
assert_exit 2 "$publish" --tag v1.0 --dir "$dist"
assert_exit 2 "$publish" --tag v1.0.0
assert_exit 2 "$publish" --dir "$dist"

# The image and its checksum are missing.
assert_exit 1 "$publish" --tag v1.0.0 --dir "$dist"
assert_output_contains "Gesto-1.0.0.dmg"

# The checksum does not match the image.
printf 'image' > "$dist/Gesto-1.0.0.dmg"
printf '%s  %s\n' "0000000000000000000000000000000000000000000000000000000000000000" "Gesto-1.0.0.dmg" \
    > "$dist/Gesto-1.0.0.dmg.sha256"
assert_exit 1 "$publish" --tag v1.0.0 --dir "$dist"

# Correct files, but no repository to publish to.
(cd "$dist" && shasum -a 256 Gesto-1.0.0.dmg > Gesto-1.0.0.dmg.sha256)
assert_exit 3 env -u GH_REPO "$publish" --tag v1.0.0 --dir "$dist"
assert_output_contains "GH_REPO"

# None of the cases above may have reached gh.
if [ -e "$TEST_TMP/gh-called" ]; then
    echo "FAIL: publish-draft.sh called gh:"
    sed 's/^/    /' "$TEST_TMP/gh-called"
    failures=$((failures + 1))
fi

finish
