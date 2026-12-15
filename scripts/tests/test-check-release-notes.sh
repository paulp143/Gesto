#!/bin/bash
# Tests check-release-notes.sh: arguments, exit codes and the hand-over to the checker (issues #245, #266).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

script="$scripts_dir/release/check-release-notes.sh"
notes="$TEST_TMP/ReleaseNotes.md"
english="$TEST_TMP/ReleaseNotes.en.md"
printf '# Neuerungen in Gesto\n\n## 1.2.3\n' > "$notes"
printf "# What's New in Gesto\n\n## 1.2.3\n" > "$english"

# A fake checker that records its arguments and exits with FAKE_CHECKER_EXIT (default 0).
fake="$TEST_TMP/fake-checker.sh"
cat > "$fake" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" > "$FAKE_CHECKER_LOG"
exit "${FAKE_CHECKER_EXIT:-0}"
FAKE
chmod +x "$fake"
export FAKE_CHECKER_LOG="$TEST_TMP/args.txt"

assert_exit 2 bash "$script" --version 1.0 --file "$notes" --english-file "$english"
assert_exit 2 bash "$script" --version v1.2.3 --file "$notes" --english-file "$english"
assert_exit 2 bash "$script" --foo
assert_exit 2 bash "$script" --version
assert_exit 2 bash "$script" --english-file
assert_exit 1 bash "$script" --file "$TEST_TMP/missing.md" --english-file "$english"
assert_output_contains "not found"
assert_exit 1 bash "$script" --file "$notes" --english-file "$TEST_TMP/missing.en.md"
assert_output_contains "missing.en.md not found"

export RELEASE_NOTES_CHECKER="$fake"
assert_exit 0 bash "$script" --version 1.2.3 --file "$notes" --english-file "$english"
assert_exit 0 test "$(cat "$FAKE_CHECKER_LOG")" = "$notes $english --version 1.2.3"
assert_exit 0 bash "$script" --file "$notes" --english-file "$english"
assert_exit 0 test "$(cat "$FAKE_CHECKER_LOG")" = "$notes $english"
export FAKE_CHECKER_EXIT=1
assert_exit 1 bash "$script" --version 1.2.3 --file "$notes" --english-file "$english"
unset FAKE_CHECKER_EXIT

# The defaults are the two files in the repository root.
repo_root=$(cd "$scripts_dir/.." && pwd)
assert_exit 0 bash "$script"
assert_exit 0 test "$(cat "$FAKE_CHECKER_LOG")" = "$repo_root/ReleaseNotes.md $repo_root/ReleaseNotes.en.md"
unset RELEASE_NOTES_CHECKER

finish
