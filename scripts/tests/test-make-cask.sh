#!/bin/bash
# Tests for scripts/release/make-cask.sh (issue #135).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

make_cask="$scripts_dir/release/make-cask.sh"
hash=$(printf 'a%.0s' $(seq 1 64))

# write_checksum <file> <hash> <dmg name>: a checksum file in the format of checksum.sh.
write_checksum() {
    printf '%s  %s\n' "$2" "$3" >"$1"
}

write_checksum "$TEST_TMP/good.sha256" "$hash" "Gesto-1.2.3.dmg"

# A valid call writes the cask and creates the output folder.
out="$TEST_TMP/tap/Casks/gesto.rb"
assert_exit 0 "$make_cask" --version 1.2.3 --checksum-file "$TEST_TMP/good.sha256" --output "$out"
assert_output_contains "wrote $out"
assert_file_contains "$out" 'cask "gesto" do'
assert_file_contains "$out" 'version "1.2.3"'
assert_file_contains "$out" "sha256 \"$hash\""
assert_file_contains "$out" 'releases/download/v#{version}/Gesto-#{version}.dmg'
assert_file_contains "$out" '  auto_updates true'
# brew style (Cask/StanzaGrouping) wants auto_updates and depends_on in one group, without a blank line between.
if ! grep -A1 -F '  auto_updates true' "$out" | grep -q -F '  depends_on macos:'; then
    echo "FAIL: depends_on does not follow auto_updates directly"
    failures=$((failures + 1))
fi
assert_file_contains "$out" 'depends_on macos: :sonoma'
assert_file_contains "$out" 'app "Gesto.app"'
assert_file_contains "$out" 'uninstall quit: "com.gesto.app"'
assert_file_contains "$out" 'com.gesto.app.plist'
assert_file_contains "$out" 'com.paulp143.gesto.plist'
assert_file_contains "$out" '#first-launch'
assert_file_lacks "$out" 'no-quarantine'

# The generated file is valid Ruby (the cask format is Ruby), so a quoting or heredoc slip is caught here.
if command -v ruby >/dev/null 2>&1; then
    assert_exit 0 ruby -c "$out"
else
    echo "FAIL: ruby is needed to check the syntax of the generated cask"
    failures=$((failures + 1))
fi

# Two runs write identical files.
assert_exit 0 "$make_cask" --version 1.2.3 --checksum-file "$TEST_TMP/good.sha256" --output "$TEST_TMP/second.rb"
if ! cmp -s "$out" "$TEST_TMP/second.rb"; then
    echo "FAIL: two runs wrote different files"
    failures=$((failures + 1))
fi

# Invalid versions are usage errors.
for bad in v1.2.3 1.2 01.2.3 1.2.3-beta; do
    assert_exit 2 "$make_cask" --version "$bad" --checksum-file "$TEST_TMP/good.sha256" --output "$TEST_TMP/bad.rb"
done

# Checksum file problems.
assert_exit 2 "$make_cask" --version 1.2.3 --checksum-file "$TEST_TMP/missing.sha256" --output "$TEST_TMP/bad.rb"

upper=$(printf 'A%.0s' $(seq 1 64))
write_checksum "$TEST_TMP/upper.sha256" "$upper" "Gesto-1.2.3.dmg"
assert_exit 2 "$make_cask" --version 1.2.3 --checksum-file "$TEST_TMP/upper.sha256" --output "$TEST_TMP/bad.rb"

short=$(printf 'a%.0s' $(seq 1 63))
write_checksum "$TEST_TMP/short.sha256" "$short" "Gesto-1.2.3.dmg"
assert_exit 2 "$make_cask" --version 1.2.3 --checksum-file "$TEST_TMP/short.sha256" --output "$TEST_TMP/bad.rb"

write_checksum "$TEST_TMP/other.sha256" "$hash" "Gesto-1.2.4.dmg"
assert_exit 2 "$make_cask" --version 1.2.3 --checksum-file "$TEST_TMP/other.sha256" --output "$TEST_TMP/bad.rb"

{
    printf '%s  Gesto-1.2.3.dmg\n' "$hash"
    printf '%s  Gesto-1.2.3.dmg\n' "$hash"
} >"$TEST_TMP/two.sha256"
assert_exit 2 "$make_cask" --version 1.2.3 --checksum-file "$TEST_TMP/two.sha256" --output "$TEST_TMP/bad.rb"

printf '%s Gesto-1.2.3.dmg\n' "$hash" >"$TEST_TMP/onespace.sha256"
assert_exit 2 "$make_cask" --version 1.2.3 --checksum-file "$TEST_TMP/onespace.sha256" --output "$TEST_TMP/bad.rb"

# Missing and unknown options.
assert_exit 2 "$make_cask" --version 1.2.3 --checksum-file "$TEST_TMP/good.sha256"
assert_exit 2 "$make_cask" --checksum-file "$TEST_TMP/good.sha256" --output "$TEST_TMP/bad.rb"
assert_exit 2 "$make_cask" --version 1.2.3 --output "$TEST_TMP/bad.rb"
assert_exit 2 "$make_cask" --version 1.2.3 --checksum-file "$TEST_TMP/good.sha256" --output "$TEST_TMP/bad.rb" --foo
assert_exit 2 "$make_cask"

# Nothing is written when an argument is invalid.
if [ -e "$TEST_TMP/bad.rb" ]; then
    echo "FAIL: an invalid call wrote the output file"
    failures=$((failures + 1))
fi

finish
