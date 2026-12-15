#!/bin/bash
# Finds German UI text that is not a pair of Localization.text(de:en:) in the files listed in
# ui-strings-files.txt (issues #264, #265, #267). A string literal counts as German when it has an umlaut or ß, a
# German function word, or is one of a few typical single UI words. Comment lines, lines with a `de: "` pair and
# the entries of ui-strings-allowlist.txt are skipped. The scan itself is checked first on temporary files.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

repo_root=$(cd "$scripts_dir/.." && pwd)
files_list="$scripts_dir/tests/ui-strings-files.txt"
allowlist="$scripts_dir/tests/ui-strings-allowlist.txt"

# scan_file <file> <allowlist-or-empty> <display-name>: prints "<display-name>:<line>: <text>" per finding.
# Exit 1 if there is a finding.
scan_file() {
    perl -CSDA -Mutf8 -e '
        use strict; use warnings;
        my ($file, $allow, $display) = @ARGV;
        my @allow;
        if ($allow ne "" && open(my $handle, "<", $allow)) {
            while (my $entry = <$handle>) {
                chomp $entry; $entry =~ s/^\s+|\s+$//g;
                next if $entry eq "" || $entry =~ /^#/;
                my ($path, $text) = split(/\|/, $entry, 2);
                push @allow, [$path, $text] if defined $text;
            }
            close $handle;
        }
        open(my $in, "<", $file) or die "cannot read $file\n";
        my $filler = qr/\b(?:und|nicht|oder|der|die|das|ist|mit|für|kein|keine|wird|werden|bei|zum|zur|Sie|beim|noch|schon)\b/;
        my $single = qr/^(?:Gesten|Geste|Allgemein|Darstellung|Fertig|Abbrechen|Einstellungen|Gesperrt|Berechtigungen|Aufnehmen|Zurücksetzen|Löschen|Hinzufügen|Entfernen|Speichern|Neuerungen|Aktiv|Pausiert|Beenden)…?$/;
        my $found = 0;
        while (my $line = <$in>) {
            chomp $line;
            next if $line =~ m{^\s*(?://|\*|/\*)};
            next if index($line, "de: \"") >= 0;
            my $hit = 0;
            while ($line =~ /"((?:[^"\\]|\\.)*)"/g) {
                my $literal = $1;
                if ($literal =~ /[äöüÄÖÜß]/ || $literal =~ $filler || $literal =~ $single) { $hit = 1; last; }
            }
            next unless $hit;
            my $skip = 0;
            for my $entry (@allow) {
                if ($entry->[0] eq $display && index($line, $entry->[1]) >= 0) { $skip = 1; last; }
            }
            next if $skip;
            print "$display:$.: $line\n";
            $found = 1;
        }
        exit($found ? 1 : 0);
    ' "$1" "$2" "$3"
}

# --- Self test of the scan -------------------------------------------------------------------------------------
sample="$TEST_TMP/sample.swift"
check_sample() { printf '%s\n' "$1" > "$sample"; scan_file "$sample" "" "sample.swift"; }

assert_exit 1 check_sample 'let a = "Grüße"'
assert_exit 1 check_sample 'let a = "Gesten"'
assert_exit 1 check_sample 'let a = "Bitte nicht klicken"'
assert_exit 0 check_sample 'Localization.text(de: "Grüße", en: "Hi")'
assert_exit 0 check_sample '    de: "Grüße",'
assert_exit 0 check_sample '// "Grüße"'
assert_exit 0 check_sample '/// "Gesten und mehr"'
assert_exit 0 check_sample 'let a = "Spotlight"'
assert_exit 0 check_sample 'let a = "Back"'

printf '%s\n' '# comment' 'sample.swift|Grüße' > "$TEST_TMP/allow.txt"
printf '%s\n' 'let a = "Grüße"' > "$sample"
assert_exit 0 scan_file "$sample" "$TEST_TMP/allow.txt" "sample.swift"
assert_exit 1 scan_file "$sample" "$TEST_TMP/allow.txt" "other.swift"

# --- The real files --------------------------------------------------------------------------------------------
include="$TEST_TMP/include.list"
exclude="$TEST_TMP/exclude.list"
: > "$include"
: > "$exclude"
while IFS= read -r pattern || [ -n "$pattern" ]; do
    case $pattern in ''|'#'*) continue ;; esac
    if [ "${pattern#!}" != "$pattern" ]; then
        # shellcheck disable=SC2086
        for path in "$repo_root"/${pattern#!}; do [ -f "$path" ] && echo "$path" >> "$exclude"; done
    else
        # shellcheck disable=SC2086
        for path in "$repo_root"/$pattern; do [ -f "$path" ] && echo "$path" >> "$include"; done
    fi
done < "$files_list"
sort -u "$include" -o "$include"
sort -u "$exclude" -o "$exclude"
comm -23 "$include" "$exclude" > "$TEST_TMP/scan.list"

count=0
: > "$TEST_TMP/findings"
while IFS= read -r path; do
    count=$((count + 1))
    scan_file "$path" "$allowlist" "${path#"$repo_root"/}" >> "$TEST_TMP/findings" || true
done < "$TEST_TMP/scan.list"

if [ -s "$TEST_TMP/findings" ]; then
    echo "FAIL: German UI text without an English pair:"
    sed 's/^/    /' "$TEST_TMP/findings"
    failures=$((failures + 1))
else
    echo "ok: no untranslated German literals in $count files"
fi

finish
