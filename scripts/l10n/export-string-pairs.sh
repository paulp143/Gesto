#!/bin/bash
# Lists every Localization.text(de:en:) pair of Swift files as a Markdown table for proofreading (issue #267).
# Usage: export-string-pairs.sh OUTPUT_FILE PATH...
# Every PATH is a Swift file or a folder that is searched for *.swift files. The table has one row per pair
# (path relative to the repository, line of the German text, German, English), sorted by path and line.
# The output is a working file: write it to ~/projects/Gesto-local/Gesto-logs/, never into the repository.
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/../.." && pwd)

usage() {
    echo "usage: export-string-pairs.sh OUTPUT_FILE PATH..." >&2
    exit 2
}

[ $# -ge 2 ] || usage
output=$1
shift

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

: > "$work/files"
for path in "$@"; do
    if [ -d "$path" ]; then
        find "$path" -type f -name '*.swift' >> "$work/files"
    elif [ -f "$path" ]; then
        echo "$path" >> "$work/files"
    else
        echo "error: $path not found" >&2
        exit 1
    fi
done
LC_ALL=C sort -u "$work/files" -o "$work/files"

: > "$work/rows"
while IFS= read -r file; do
    perl -CSDA -Mutf8 -e '
        use strict; use warnings;
        my ($file, $root) = @ARGV;
        open(my $in, "<", $file) or die "cannot read $file\n";
        local $/;
        my $text = <$in>;
        my $shown = $file;
        $shown = substr($shown, length($root) + 1) if index($shown, $root . "/") == 0;
        while ($text =~ /de:\s*"((?:[^"\\]|\\.)*)"\s*,\s*en:\s*"((?:[^"\\]|\\.)*)"/gs) {
            my ($german, $english) = ($1, $2);
            my $line = 1 + (substr($text, 0, $-[0]) =~ tr/\n//);
            s/\|/\\|/g for $german, $english;
            print "$shown:$line | $german | $english |\n";
        }
    ' "$file" "$repo_root" >> "$work/rows"
done < "$work/files"

{
    echo "# Textpaare zum Gegenlesen"
    echo
    echo "Erzeugt: $(date +%d.%m.%Y)"
    echo
    echo "| Datei:Zeile | Deutsch | Englisch |"
    echo "|---|---|---|"
    sed 's/^/| /' "$work/rows"
} > "$output"

echo "wrote $(wc -l < "$work/rows" | tr -d ' ') pairs to $output"
