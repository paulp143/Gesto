#!/bin/bash
# Tests check-release-notes.sh: arguments, exit codes and the hand-over to the checker (issue #245).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

script="$scripts_dir/release/check-release-notes.sh"
notes="$TEST_TMP/ReleaseNotes.md"
printf '# Neuerungen in Gesto\n\n## 1.2.3\n' > "$notes"

# A fake checker that records its arguments and exits with FAKE_CHECKER_EXIT (default 0).
fake="$TEST_TMP/fake-checker.sh"
cat > "$fake" <<'FAKE'
#!/bin/bash
printf '%s\n' "$*" > "$FAKE_CHECKER_LOG"
exit "${FAKE_CHECKER_EXIT:-0}"
FAKE
chmod +x "$fake"
export FAKE_CHECKER_LOG="$TEST_TMP/args.txt"

assert_exit 2 bash "$script" --version 1.0 --file "$notes"
assert_exit 2 bash "$script" --version v1.2.3 --file "$notes"
assert_exit 2 bash "$script" --foo
assert_exit 2 bash "$script" --version
assert_exit 1 bash "$script" --file "$TEST_TMP/missing.md"
assert_output_contains "not found"

export RELEASE_NOTES_CHECKER="$fake"
assert_exit 0 bash "$script" --version 1.2.3 --file "$notes"
assert_exit 0 test "$(cat "$FAKE_CHECKER_LOG")" = "$notes --version 1.2.3"
assert_exit 0 bash "$script" --file "$notes"
assert_exit 0 test "$(cat "$FAKE_CHECKER_LOG")" = "$notes"
export FAKE_CHECKER_EXIT=1
assert_exit 1 bash "$script" --version 1.2.3 --file "$notes"
unset FAKE_CHECKER_EXIT RELEASE_NOTES_CHECKER

finish
