#!/bin/bash
# Tests scripts/l10n/export-string-pairs.sh: it lists every Localization.text(de:en:) pair of Swift files as a table
# for proofreading (issue #267), also pairs over several lines, with interpolation and with a bar in the text.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

script="$scripts_dir/l10n/export-string-pairs.sh"
src="$TEST_TMP/src"
mkdir -p "$src/sub"
cat > "$src/b.swift" <<'SWIFT'
let a = Localization.text(de: "Speichern", en: "Save")
let b = Localization.text(
    de: "Datei \(name) | gelöscht",
    en: "File \(name) | deleted"
)
SWIFT
cat > "$src/sub/a.swift" <<'SWIFT'
// no pair here
Localization.text(de: "Ja", en: "Yes")
SWIFT
printf '%s\n' 'not swift: de: "X", en: "Y"' > "$src/ignored.txt"

assert_exit 2 bash "$script"
assert_exit 2 bash "$script" "$TEST_TMP/only-output.md"

out="$TEST_TMP/pairs.md"
assert_exit 0 bash "$script" "$out" "$src"
assert_output_contains "wrote 3 pairs"
assert_file_contains "$out" "# Textpaare zum Gegenlesen"
assert_file_contains "$out" "| Datei:Zeile | Deutsch | Englisch |"
assert_file_contains "$out" "b.swift:1 | Speichern | Save |"
assert_file_contains "$out" 'b.swift:3 | Datei \(name) \| gelöscht | File \(name) \| deleted |'
assert_file_contains "$out" "sub/a.swift:2 | Ja | Yes |"
assert_file_lacks "$out" "ignored.txt"
assert_exit 0 test "$(grep -c '^| .*\.swift:' "$out")" = "3"

# Sorted by path, then by line: b.swift comes before sub/a.swift.
assert_exit 0 test "$(grep -n 'b.swift:1' "$out" | cut -d: -f1)" -lt "$(grep -n 'sub/a.swift:2' "$out" | cut -d: -f1)"

# A single file works as an argument too.
assert_exit 0 bash "$script" "$TEST_TMP/one.md" "$src/sub/a.swift"
assert_output_contains "wrote 1 pairs"

finish
