#!/bin/bash
# Checks that every process with user-visible text sets the UI language (issues #264, #265): each entry of
# language-entry-points.txt names a file and the text it must contain, for example the call of
# Localization.configure. Without it, users of other languages would silently see German, the default before
# configuration. The check itself is tested first on temporary files.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

repo_root=$(cd "$scripts_dir/.." && pwd)
list="$scripts_dir/tests/language-entry-points.txt"

# check_entries <list-file> <root>: prints a line per problem. Exit 1 if there is a problem, else prints the count.
check_entries() {
    local problems=0 count=0 line path text
    while IFS= read -r line || [ -n "$line" ]; do
        case $line in ''|'#'*) continue ;; esac
        path=${line%%|*}
        text=${line#*|}
        count=$((count + 1))
        if [ ! -f "$2/$path" ]; then
            echo "missing entry point file: $path"
            problems=$((problems + 1))
        elif ! grep -F -q -- "$text" "$2/$path"; then
            echo "$path: no language configuration ($text)"
            problems=$((problems + 1))
        fi
    done < "$1"
    [ "$problems" -eq 0 ] || return 1
    echo "ok: $count entry points configure the UI language"
}

# --- Self test of the check ------------------------------------------------------------------------------------
mkdir -p "$TEST_TMP/root"
printf '%s\n' 'Localization.configure(x)' > "$TEST_TMP/root/with.swift"
printf '%s\n' 'print(1)' > "$TEST_TMP/root/without.swift"

printf '%s\n' '# comment' 'with.swift|Localization.configure(' > "$TEST_TMP/good.txt"
assert_exit 0 check_entries "$TEST_TMP/good.txt" "$TEST_TMP/root"
assert_output_contains "1 entry points"

printf '%s\n' 'without.swift|Localization.configure(' > "$TEST_TMP/bad.txt"
assert_exit 1 check_entries "$TEST_TMP/bad.txt" "$TEST_TMP/root"
assert_output_contains "without.swift: no language configuration"

printf '%s\n' 'gone.swift|Localization.configure(' > "$TEST_TMP/gone.txt"
assert_exit 1 check_entries "$TEST_TMP/gone.txt" "$TEST_TMP/root"
assert_output_contains "missing entry point file: gone.swift"

: > "$TEST_TMP/empty.txt"
assert_exit 0 check_entries "$TEST_TMP/empty.txt" "$TEST_TMP/root"
assert_output_contains "0 entry points"

# --- The real list ---------------------------------------------------------------------------------------------
assert_exit 0 check_entries "$list" "$repo_root"
cat "$TEST_TMP/out"

finish
