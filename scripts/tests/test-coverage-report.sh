#!/bin/bash
# Tests for scripts/ci/coverage-report.sh (issues #156, #157, #161).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

script="$scripts_dir/ci/coverage-report.sh"

# GestoCore coverage as llvm-cov exports it: test files and .build checkouts must not count. The
# totals block deliberately includes them, so a script that trusts it gets 610/660 instead of 110/150.
cat > "$TEST_TMP/core.json" <<'EOF'
{"data":[{"files":[
  {"filename":"/fake/root/GestoCore/Sources/GestoCore/A.swift","summary":{"lines":{"count":100,"covered":90}}},
  {"filename":"/fake/root/GestoCore/Sources/GestoCore/Sub/B.swift","summary":{"lines":{"count":50,"covered":20}}},
  {"filename":"/fake/root/GestoCore/Sources/GestoCore/Empty.swift","summary":{"lines":{"count":0,"covered":0}}},
  {"filename":"/fake/root/GestoCore/Tests/GestoCoreTests/ATests.swift","summary":{"lines":{"count":500,"covered":500}}},
  {"filename":"/fake/root/GestoCore/.build/checkouts/X/Sources/X.swift","summary":{"lines":{"count":10,"covered":0}}}
],"totals":{"lines":{"count":660,"covered":610}}}]}
EOF

# GestoMac coverage as xccov exports it: only the .app target counts. The GestoCore target and the
# test bundle repeat files with their own (partial) numbers.
cat > "$TEST_TMP/app.json" <<'EOF'
{"targets":[
  {"name":"Gesto Debug.app","files":[
    {"path":"/fake/root/GestoMac/Sources/GestoMac/Logic.swift","coveredLines":80,"executableLines":100},
    {"path":"/fake/root/GestoMac/Sources/GestoMac/View.swift","coveredLines":0,"executableLines":100}]},
  {"name":"GestoCore","files":[
    {"path":"/fake/root/GestoCore/Sources/GestoCore/A.swift","coveredLines":1,"executableLines":100}]},
  {"name":"GestoMacTests.xctest","files":[
    {"path":"/fake/root/GestoMac/Sources/GestoMac/Logic.swift","coveredLines":80,"executableLines":100}]}]}
EOF

# Same report with a second .app target, and with none.
sed 's|{"name":"GestoCore"|{"name":"Other.app","files":[]},\n  {"name":"GestoCore"|' "$TEST_TMP/app.json" > "$TEST_TMP/app-two.json"
sed 's|"Gesto Debug.app"|"Gesto Debug"|' "$TEST_TMP/app.json" > "$TEST_TMP/app-none.json"

# Only a test file, and only an empty source file.
# The exact value (2/3 = 66.666...) is below the rounded one (66.67): only a comparison on the rounded
# value lets the minimum 66.67 pass.
cat > "$TEST_TMP/core-round.json" <<'EOF'
{"data":[{"files":[
  {"filename":"/fake/root/GestoCore/Sources/GestoCore/A.swift","summary":{"lines":{"count":3,"covered":2}}}
],"totals":{"lines":{"count":3,"covered":2}}}]}
EOF
# 59.996 % is shown as 60.00 %, so that file is not below 60 %; 59.99 % is.
cat > "$TEST_TMP/core-boundary.json" <<'EOF'
{"data":[{"files":[
  {"filename":"/fake/root/GestoCore/Sources/GestoCore/Shown60.swift","summary":{"lines":{"count":100000,"covered":59996}}},
  {"filename":"/fake/root/GestoCore/Sources/GestoCore/Below.swift","summary":{"lines":{"count":10000,"covered":5999}}}
],"totals":{"lines":{"count":110000,"covered":65995}}}]}
EOF
cat > "$TEST_TMP/core-tests-only.json" <<'EOF'
{"data":[{"files":[
  {"filename":"/fake/root/GestoCore/Tests/GestoCoreTests/ATests.swift","summary":{"lines":{"count":5,"covered":5}}}
]}]}
EOF
cat > "$TEST_TMP/core-empty-only.json" <<'EOF'
{"data":[{"files":[
  {"filename":"/fake/root/GestoCore/Sources/GestoCore/Empty.swift","summary":{"lines":{"count":0,"covered":0}}}
]}]}
EOF
echo '{' > "$TEST_TMP/bad.json"

# section <file> <heading>: prints the lines of one "### " section of a generated markdown report.
section() { awk -v h="$2" '$0 == h { on = 1; next } /^### / { on = 0 } on' "$1"; }

# assert_section_has / assert_section_lacks <file> <heading> <text>
assert_section_has() {
    if ! section "$1" "$2" | grep -F -q -- "$3"; then
        echo "FAIL: section '$2' does not contain '$3'"
        failures=$((failures + 1))
    fi
}
assert_section_lacks() {
    if section "$1" "$2" | grep -F -q -- "$3"; then
        echo "FAIL: section '$2' contains '$3'"
        failures=$((failures + 1))
    fi
}

a_path="GestoCore/Sources/GestoCore/A.swift"
b_path="GestoCore/Sources/GestoCore/Sub/B.swift"
view_path="GestoMac/Sources/GestoMac/View.swift"

# 1. core without options: only Sources count (110/150); a missing exclusion list is no problem.
assert_exit 0 "$script" --module core --codecov-json "$TEST_TMP/core.json" --output-dir "$TEST_TMP/out-1"
assert_output_contains "core total: 73.33 % (110/150 lines, 3 files, 0 excluded)"

# 2. Outputs carry repo-relative paths only, and nothing from Tests/ or .build/.
assert_file_contains "$TEST_TMP/out-1/coverage-core.md" "$b_path"
assert_file_lacks "$TEST_TMP/out-1/coverage-core.md" "/fake/root"
assert_file_lacks "$TEST_TMP/out-1/coverage-core.tsv" "Tests/"
assert_file_lacks "$TEST_TMP/out-1/coverage-core.tsv" ".build"
assert_file_contains "$TEST_TMP/out-1/coverage-core.json" "/fake/root"

# 3. Gap list: B (40 %) is a gap, a file without executable lines is not.
assert_section_has "$TEST_TMP/out-1/coverage-core.md" "### Files below 60 %" "$b_path"
assert_section_lacks "$TEST_TMP/out-1/coverage-core.md" "### Files below 60 %" "Empty.swift"
assert_section_lacks "$TEST_TMP/out-1/coverage-core.md" "### Files below 60 %" "$a_path"

# 4. An exclusion leaves the total and is listed with its reason.
printf '# comment\n\ncore %s  # thin wrapper\n' "$b_path" > "$TEST_TMP/exclude-ok.txt"
assert_exit 0 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --exclude "$TEST_TMP/exclude-ok.txt" --output-dir "$TEST_TMP/out-4"
assert_output_contains "core total: 90.00 % (90/100 lines, 2 files, 1 excluded)"
assert_section_has "$TEST_TMP/out-4/coverage-core.md" "### Excluded files" "thin wrapper"
assert_section_lacks "$TEST_TMP/out-4/coverage-core.md" "### Files below 60 %" "$b_path"

# An exclusion of the other module is ignored.
printf 'app %s  # not for core\n' "$view_path" > "$TEST_TMP/exclude-other.txt"
assert_exit 0 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --exclude "$TEST_TMP/exclude-other.txt" --output-dir "$TEST_TMP/out-4b"
assert_output_contains "(110/150 lines, 3 files, 0 excluded)"

# 5. An excluded path that is not in the report fails: a renamed file must leave the list.
printf 'core GestoCore/Sources/GestoCore/Gone.swift  # renamed\n' > "$TEST_TMP/exclude-gone.txt"
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --exclude "$TEST_TMP/exclude-gone.txt" --output-dir "$TEST_TMP/out-5"
assert_output_contains "excluded file not in the coverage report"

# 6. An exclusion needs a reason.
printf 'core %s\n' "$a_path" > "$TEST_TMP/exclude-noreason.txt"
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --exclude "$TEST_TMP/exclude-noreason.txt" --output-dir "$TEST_TMP/out-6"
printf 'core %s  #   \n' "$a_path" > "$TEST_TMP/exclude-emptyreason.txt"
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --exclude "$TEST_TMP/exclude-emptyreason.txt" --output-dir "$TEST_TMP/out-6b"

# 7. Minimum: compared on the rounded value that is shown (73.33), so equality passes.
printf 'core 73.0\n' > "$TEST_TMP/min-low.txt"
assert_exit 0 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --threshold "$TEST_TMP/min-low.txt" --output-dir "$TEST_TMP/out-7a"
assert_output_contains "core minimum 73.0 %: ok"
printf '# comment\ncore 73.33\napp 50\n' > "$TEST_TMP/min-equal.txt"
assert_exit 0 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --threshold "$TEST_TMP/min-equal.txt" --output-dir "$TEST_TMP/out-7b"
printf 'core 73.34\n' > "$TEST_TMP/min-high.txt"
assert_exit 1 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --threshold "$TEST_TMP/min-high.txt" --output-dir "$TEST_TMP/out-7c"
assert_output_contains "core coverage 73.33 % is below the minimum 73.34 %"
assert_file_contains "$TEST_TMP/out-7c/coverage-core.md" "## Coverage core"

printf 'core 66.67\n' > "$TEST_TMP/min-round.txt"
assert_exit 0 "$script" --module core --codecov-json "$TEST_TMP/core-round.json" \
    --threshold "$TEST_TMP/min-round.txt" --output-dir "$TEST_TMP/out-7d"
printf 'core 66.68\n' > "$TEST_TMP/min-round-high.txt"
assert_exit 1 "$script" --module core --codecov-json "$TEST_TMP/core-round.json" \
    --threshold "$TEST_TMP/min-round-high.txt" --output-dir "$TEST_TMP/out-7e"

# 7b. The gap list uses the rounded value too: Below.swift (59.99 %) is listed, Shown60.swift (60.00 %) is not.
assert_exit 0 "$script" --module core --codecov-json "$TEST_TMP/core-boundary.json" --output-dir "$TEST_TMP/out-7f"
awk '/^### Files below 60 %/ { on = 1; next } /^### / { on = 0 } on' "$TEST_TMP/out-7f/coverage-core.md" > "$TEST_TMP/gaps-7f.md"
assert_file_contains "$TEST_TMP/gaps-7f.md" "Below.swift | 5999/10000 | 59.99 %"
assert_file_lacks "$TEST_TMP/gaps-7f.md" "Shown60.swift"

# 8. A minimum file without the module, or with a bad line, is an input error.
printf 'app 50\n' > "$TEST_TMP/min-app-only.txt"
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --threshold "$TEST_TMP/min-app-only.txt" --output-dir "$TEST_TMP/out-8a"
assert_output_contains "no minimum for module core"
printf 'core abc\n' > "$TEST_TMP/min-bad.txt"
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --threshold "$TEST_TMP/min-bad.txt" --output-dir "$TEST_TMP/out-8b"

# 9. --summary appends and never truncates, also when the minimum fails.
printf 'previous\n' > "$TEST_TMP/summary.md"
assert_exit 0 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --summary "$TEST_TMP/summary.md" --output-dir "$TEST_TMP/out-9"
assert_file_contains "$TEST_TMP/summary.md" "previous"
assert_file_contains "$TEST_TMP/summary.md" "### Coverage core"
assert_file_contains "$TEST_TMP/summary.md" "73.33 %"
assert_exit 1 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --threshold "$TEST_TMP/min-high.txt" --summary "$TEST_TMP/summary.md" --output-dir "$TEST_TMP/out-9b"
assert_file_contains "$TEST_TMP/summary.md" "FAILED"
assert_file_contains "$TEST_TMP/summary.md" "previous"

# 10. app: only the .app target counts; the exclusion removes the view.
assert_exit 0 "$script" --module app --xccov-json "$TEST_TMP/app.json" --output-dir "$TEST_TMP/out-10a"
assert_output_contains "app total: 40.00 % (80/200 lines, 2 files, 0 excluded)"
assert_file_lacks "$TEST_TMP/out-10a/coverage-app.md" "GestoCore/Sources"
assert_file_lacks "$TEST_TMP/out-10a/coverage-app.md" "/fake/root"
printf 'app %s  # pure view\n' "$view_path" > "$TEST_TMP/exclude-view.txt"
assert_exit 0 "$script" --module app --xccov-json "$TEST_TMP/app.json" \
    --exclude "$TEST_TMP/exclude-view.txt" --output-dir "$TEST_TMP/out-10b"
assert_output_contains "app total: 80.00 % (80/100 lines, 1 files, 1 excluded)"

# xcresult input goes through xcrun: a fake xcrun stands in for the real one.
cat > "$TEST_TMP/fake-xcrun" <<EOF
#!/bin/bash
[ "\$1 \$2 \$3 \$4 \$5" = "xccov view --report --json $TEST_TMP/fake.xcresult" ] || exit 64
cat "$TEST_TMP/app.json"
EOF
chmod +x "$TEST_TMP/fake-xcrun"
mkdir "$TEST_TMP/fake.xcresult"
XCRUN="$TEST_TMP/fake-xcrun" assert_exit 0 "$script" --module app --xcresult "$TEST_TMP/fake.xcresult" \
    --output-dir "$TEST_TMP/out-10c"
assert_output_contains "app total: 40.00 %"
# xcrun missing is an environment error; a failing xccov (corrupt bundle) and a non-directory are input errors.
XCRUN="$TEST_TMP/no-such-xcrun" assert_exit 3 "$script" --module app --xcresult "$TEST_TMP/fake.xcresult" \
    --output-dir "$TEST_TMP/out-10d"
assert_output_contains "xcrun not found"
printf '#!/bin/bash\nexit 1\n' > "$TEST_TMP/failing-xcrun"
chmod +x "$TEST_TMP/failing-xcrun"
XCRUN="$TEST_TMP/failing-xcrun" assert_exit 2 "$script" --module app --xcresult "$TEST_TMP/fake.xcresult" \
    --output-dir "$TEST_TMP/out-10e"
assert_output_contains "xccov could not read"
XCRUN="$TEST_TMP/fake-xcrun" assert_exit 2 "$script" --module app --xcresult "$TEST_TMP/app.json" \
    --output-dir "$TEST_TMP/out-10f"
assert_output_contains "directory not found"
# xcrun is not needed for an already exported JSON.
XCRUN="$TEST_TMP/no-such-xcrun" assert_exit 0 "$script" --module app --xccov-json "$TEST_TMP/app.json" \
    --output-dir "$TEST_TMP/out-10g"

# 11. Exactly one .app target is expected.
assert_exit 2 "$script" --module app --xccov-json "$TEST_TMP/app-two.json" --output-dir "$TEST_TMP/out-11a"
assert_output_contains "expected exactly one .app target"
assert_exit 2 "$script" --module app --xccov-json "$TEST_TMP/app-none.json" --output-dir "$TEST_TMP/out-11b"
assert_output_contains "expected exactly one .app target"

# 12. No source files, or no executable lines, is an error, not a green 0 %.
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/core-tests-only.json" --output-dir "$TEST_TMP/out-12a"
assert_output_contains "no source files"
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/core-empty-only.json" --output-dir "$TEST_TMP/out-12b"
assert_output_contains "no executable lines"

# 13. Usage errors.
assert_exit 2 "$script"
assert_exit 2 "$script" --module foo --codecov-json "$TEST_TMP/core.json"
assert_exit 2 "$script" --module core --xccov-json "$TEST_TMP/app.json"
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/core.json" --xccov-json "$TEST_TMP/app.json"
assert_exit 2 "$script" --module app
assert_exit 2 "$script" --module app --xccov-json "$TEST_TMP/app.json" --xcresult "$TEST_TMP/fake.xcresult"
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/missing.json"
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/core.json" --unknown
assert_exit 2 "$script" --module core --codecov-json

# 14. A missing jq is an environment error, not an input error.
JQ=/nonexistent/jq assert_exit 3 "$script" --module core --codecov-json "$TEST_TMP/core.json" \
    --output-dir "$TEST_TMP/out-14"
assert_output_contains "jq not found"

# 15. Invalid JSON.
assert_exit 2 "$script" --module core --codecov-json "$TEST_TMP/bad.json" --output-dir "$TEST_TMP/out-15"
assert_output_contains "cannot parse"

finish
