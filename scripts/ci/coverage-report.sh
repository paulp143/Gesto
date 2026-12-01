#!/bin/bash
# Line coverage report per file and module, with exclusions and an optional minimum (issues #156, #157, #161).
# Usage: coverage-report.sh --module core|app (--codecov-json FILE | --xcresult DIR | --xccov-json FILE)
#        [--exclude FILE] [--threshold FILE] [--summary FILE] [--output-dir DIR]
#
# core: the llvm-cov export JSON that `swift test --enable-code-coverage` writes
#       (path: `swift test --show-codecov-path`). Only GestoCore/Sources/GestoCore counts.
# app:  `xcrun xccov view --report --json` of an .xcresult (or a saved copy via --xccov-json). Only the
#       target whose name ends in .app counts: it is the one that also lists the app files that the
#       test bundle never compiles (0 %).
#
# Exclusion list: "<module> <repo-relative path>  # <reason>", one per line; a reason is required and a
# path that is not in the report is an error. Minimum file: "<module> <percent>".
# The total is compared with the minimum on the value rounded to two decimals, the one that is shown.
#
# Exit codes: 0 ok (also equal to the minimum), 1 below the minimum, 2 usage or input error,
#             3 jq (or xcrun with --xcresult) not found.
# Environment overrides for tests: JQ (default jq), XCRUN (default xcrun).
set -euo pipefail

usage() {
    cat >&2 <<'EOF'
usage: coverage-report.sh --module core|app (--codecov-json FILE | --xcresult DIR | --xccov-json FILE)
                          [--exclude FILE] [--threshold FILE] [--summary FILE] [--output-dir DIR]
EOF
    exit 2
}

# fail <message> [exit code]
fail() {
    echo "error: $1" >&2
    exit "${2:-2}"
}

module=""
codecov_json=""
xcresult=""
xccov_json=""
exclude_file=""
threshold_file=""
summary_file=""
out="build/coverage"
while [ $# -gt 0 ]; do
    case "$1" in
        --module|--codecov-json|--xcresult|--xccov-json|--exclude|--threshold|--summary|--output-dir)
            [ $# -ge 2 ] || usage
            case "$1" in
                --module) module=$2 ;;
                --codecov-json) codecov_json=$2 ;;
                --xcresult) xcresult=$2 ;;
                --xccov-json) xccov_json=$2 ;;
                --exclude) exclude_file=$2 ;;
                --threshold) threshold_file=$2 ;;
                --summary) summary_file=$2 ;;
                --output-dir) out=$2 ;;
            esac
            shift 2
            ;;
        *) usage ;;
    esac
done

case "$module" in
    core)
        [ -n "$codecov_json" ] && [ -z "$xcresult" ] && [ -z "$xccov_json" ] || usage
        ;;
    app)
        [ -z "$codecov_json" ] || usage
        if [ -n "$xcresult" ] && [ -n "$xccov_json" ]; then usage; fi
        if [ -z "$xcresult" ] && [ -z "$xccov_json" ]; then usage; fi
        ;;
    *) usage ;;
esac

for file in "$codecov_json" "$xccov_json" "$exclude_file" "$threshold_file"; do
    [ -z "$file" ] || [ -f "$file" ] || fail "file not found: $file"
done
[ -z "$xcresult" ] || [ -d "$xcresult" ] || fail "directory not found: $xcresult"

JQ=${JQ:-jq}
command -v "$JQ" >/dev/null 2>&1 || fail "jq not found" 3
XCRUN=${XCRUN:-xcrun}
if [ -n "$xcresult" ]; then
    command -v "$XCRUN" >/dev/null 2>&1 || fail "xcrun not found" 3
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The report as given: kept as the detailed report, and the source of the per-file numbers.
if [ -n "$xcresult" ]; then
    "$XCRUN" xccov view --report --json "$xcresult" > "$work/raw.json" \
        || fail "xccov could not read $xcresult"
    source_name=$xcresult
elif [ -n "$xccov_json" ]; then
    cp "$xccov_json" "$work/raw.json"
    source_name=$xccov_json
else
    cp "$codecov_json" "$work/raw.json"
    source_name=$codecov_json
fi

# files.tsv: repo-relative path, covered lines, executable lines.
if [ "$module" = core ]; then
    "$JQ" -r '.data[0].files[] | select(.filename | test("/GestoCore/Sources/GestoCore/"))
        | [(.filename | sub("^.*/GestoCore/Sources/GestoCore/"; "GestoCore/Sources/GestoCore/")),
           .summary.lines.covered, .summary.lines.count] | @tsv' \
        "$work/raw.json" > "$work/files.tsv" 2>/dev/null || fail "cannot parse $source_name"
else
    app_targets=$("$JQ" '[.targets[] | select(.name | test("\\.app$"))] | length' "$work/raw.json" 2>/dev/null) \
        || fail "cannot parse $source_name"
    [ "$app_targets" = 1 ] \
        || fail "expected exactly one .app target in the coverage report, found $app_targets"
    "$JQ" -r '.targets[] | select(.name | test("\\.app$")) | .files[]
        | select(.path | test("/GestoMac/Sources/GestoMac/"))
        | [(.path | sub("^.*/GestoMac/Sources/GestoMac/"; "GestoMac/Sources/GestoMac/")),
           .coveredLines, .executableLines] | @tsv' \
        "$work/raw.json" > "$work/files.tsv" 2>/dev/null || fail "cannot parse $source_name"
fi
[ -s "$work/files.tsv" ] || fail "no source files of module $module in the coverage report"

# excluded.tsv: path, reason. Always created, so the awk below can rely on its file order.
: > "$work/excluded.tsv"
skip_re='^[[:space:]]*(#.*)?$'
exclude_re='^(core|app)[[:space:]]+([^[:space:]#]+)[[:space:]]+#[[:space:]]*([^[:space:]].*)$'
if [ -n "$exclude_file" ]; then
    lineno=0
    while IFS= read -r line || [ -n "$line" ]; do
        lineno=$((lineno + 1))
        if [[ "$line" =~ $skip_re ]]; then
            continue
        fi
        [[ "$line" =~ $exclude_re ]] \
            || fail "$exclude_file:$lineno: expected '<module> <path>  # <reason>'"
        [ "${BASH_REMATCH[1]}" = "$module" ] || continue
        excluded_path=${BASH_REMATCH[2]}
        reason=${BASH_REMATCH[3]//$'\t'/ }
        awk -F'\t' -v p="$excluded_path" '$1 == p { found = 1 } END { exit !found }' "$work/files.tsv" \
            || fail "excluded file not in the coverage report: $excluded_path"
        printf '%s\t%s\n' "$excluded_path" "$reason" >> "$work/excluded.tsv"
    done < "$exclude_file"
fi

# The minimum for this module, if asked for.
minimum=""
if [ -n "$threshold_file" ]; then
    threshold_re='^(core|app)[[:space:]]+([0-9]+(\.[0-9]+)?)$'
    lineno=0
    while IFS= read -r line || [ -n "$line" ]; do
        lineno=$((lineno + 1))
        if [[ "$line" =~ $skip_re ]]; then
            continue
        fi
        [[ "$line" =~ $threshold_re ]] || fail "$threshold_file:$lineno: expected '<module> <percent>'"
        if [ "${BASH_REMATCH[1]}" = "$module" ]; then
            minimum=${BASH_REMATCH[2]}
        fi
    done < "$threshold_file"
    [ -n "$minimum" ] || fail "no minimum for module $module in $threshold_file"
fi

mkdir -p "$out"
tsv="$out/coverage-$module.tsv"

# path, covered, executable, percent ("-" without executable lines), measured|excluded.
# FILENAME == ARGV[1], not NR == FNR: an empty exclusion list must not swallow the second file.
awk -F'\t' -v OFS='\t' '
    FILENAME == ARGV[1] { excluded[$1] = 1; next }
    {
        percent = ($3 > 0) ? sprintf("%.2f", $2 * 100 / $3) : "-"
        print $1, $2, $3, percent, ($1 in excluded) ? "excluded" : "measured"
    }' "$work/excluded.tsv" "$work/files.tsv" | LC_ALL=C sort -t "$(printf '\t')" -k1,1 > "$tsv"

read -r covered executable measured excluded_count <<< "$(awk -F'\t' '
    $5 == "measured" { c += $2; e += $3; n++ }
    $5 == "excluded" { x++ }
    END { printf "%d %d %d %d", c, e, n, x }' "$tsv")"
[ "$executable" -gt 0 ] || fail "no executable lines measured for module $module"
total=$(awk -v c="$covered" -v e="$executable" 'BEGIN { printf "%.2f", c * 100 / e }')
total_line="$total % ($covered/$executable lines, $measured files, $excluded_count excluded)"

passed=1
if [ -n "$minimum" ]; then
    awk -v t="$total" -v m="$minimum" 'BEGIN { exit !(t + 0 >= m + 0) }' || passed=0
fi

# Files below 60 %, worst first, selected on the rounded value that is shown. A file without executable
# lines is not a gap.
below_60=$(awk -F'\t' '$5 == "measured" && $3 > 0 && $4 + 0 < 60 { print $4 "\t" $1 "\t" $2 "/" $3 }' "$tsv" \
    | LC_ALL=C sort -t "$(printf '\t')" -k1,1n)
all_files_table=$(awk -F'\t' '{ printf "| %s | %s/%s | %s | %s |\n", $1, $2, $3, ($4 == "-" ? "-" : $4 " %"), $5 }' "$tsv")

# Per-file table and the total on stdout.
awk -F'\t' '{ printf "%-70s %6s/%-6s %8s  %s\n", $1, $2, $3, ($4 == "-" ? "-" : $4 "%"), ($5 == "excluded" ? "excluded" : "") }' "$tsv"
echo "$module total: $total_line"

{
    echo "## Coverage $module"
    echo
    echo "**Total:** $total_line"
    if [ -n "$minimum" ]; then
        echo
        if [ "$passed" = 1 ]; then echo "**Minimum:** $minimum % – passed"; else echo "**Minimum:** $minimum % – FAILED"; fi
    fi
    echo
    echo "### Files below 60 %"
    echo
    if [ -n "$below_60" ]; then
        echo "| File | Lines | Coverage |"
        echo "| --- | --- | --- |"
        while IFS=$'\t' read -r percent path lines; do
            echo "| $path | $lines | $percent % |"
        done <<< "$below_60"
    else
        echo "None."
    fi
    echo
    echo "### Excluded files"
    echo
    if [ -s "$work/excluded.tsv" ]; then
        echo "| File | Reason |"
        echo "| --- | --- |"
        awk -F'\t' '{ gsub(/\|/, "/", $2); printf "| %s | %s |\n", $1, $2 }' "$work/excluded.tsv"
    else
        echo "None."
    fi
    echo
    echo "### All files"
    echo
    echo "| File | Lines | Coverage | Status |"
    echo "| --- | --- | --- | --- |"
    echo "$all_files_table"
} > "$out/coverage-$module.md"

cp "$work/raw.json" "$out/coverage-$module.json"

if [ -n "$summary_file" ]; then
    {
        echo "### Coverage $module"
        echo
        echo "Total: $total_line"
        if [ -n "$minimum" ]; then
            echo
            if [ "$passed" = 1 ]; then echo "Minimum: $minimum % – passed"; else echo "Minimum: $minimum % – FAILED"; fi
        fi
        echo
        if [ -n "$below_60" ]; then
            echo "Files below 60 %:"
            echo
            while IFS=$'\t' read -r percent path _; do
                echo "- $path: $percent %"
            done <<< "$below_60"
            echo
        fi
        echo "<details><summary>All files</summary>"
        echo
        echo "| File | Lines | Coverage | Status |"
        echo "| --- | --- | --- | --- |"
        echo "$all_files_table"
        echo
        echo "</details>"
        echo
    } >> "$summary_file"
fi

if [ -n "$minimum" ]; then
    [ "$passed" = 1 ] || fail "$module coverage $total % is below the minimum $minimum %" 1
    echo "$module minimum $minimum %: ok"
fi
