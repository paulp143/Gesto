#!/bin/bash
# Keeps the release docs consistent: smoke test format, links, template (issues #159, #160).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

root="$scripts_dir/.."
smoke="$root/dev-docs/smoke-test.md"
releasing="$root/dev-docs/releasing.md"
template="$root/.github/ISSUE_TEMPLATE/release.md"
contributing="$root/CONTRIBUTING.md"
interface="$root/dev-docs/public-interface.md"

# check <description> <command...>: runs the command; it passes when the command succeeds.
check() {
    local description=$1
    shift
    if "$@"; then
        echo "ok: $description"
    else
        echo "FAIL: $description"
        failures=$((failures + 1))
    fi
}

# Every numbered line of the smoke test is a step with an expected result.
steps_without_result() { grep -E '^[0-9]+\. ' "$smoke" | grep -v -F -- '— **Erwartet:**'; }
no_steps_without_result() { ! steps_without_result; }

# Steps are numbered 1..N without gaps, also across the extended check.
steps_are_consecutive() {
    local numbers expected
    numbers=$(grep -E '^[0-9]+\. ' "$smoke" | grep -oE '^[0-9]+')
    expected=$(seq 1 "$(echo "$numbers" | wc -l | tr -d ' ')")
    [ -n "$numbers" ] && [ "$numbers" = "$expected" ]
}

# minutes_of <pattern>: sum of "(X min)" in the numbered section headings that match the pattern.
minutes_of() {
    grep -E '^## [0-9]+\. ' "$smoke" | grep -E -- "$1" \
        | awk '{ if (match($0, /\([0-9]+ min\)/)) { s += substr($0, RSTART + 1, RLENGTH - 6) } } END { print s + 0 }'
}
budget_within() { [ "$(minutes_of '.')" -gt 0 ] && [ "$(minutes_of '.')" -le 20 ] && [ "$(minutes_of '\(Kern\)')" -le 11 ]; }

# The release issue template has one "Section N" line per numbered smoke test section, and none more,
# plus the extended check.
template_matches_sections() {
    local sections template_sections
    sections=$(grep -E '^## [0-9]+\. ' "$smoke" | grep -oE '^## [0-9]+' | grep -oE '[0-9]+')
    template_sections=$(grep -E '^- \[ \] Section [0-9]+:' "$template" | grep -oE 'Section [0-9]+' | grep -oE '[0-9]+')
    [ -n "$sections" ] && [ "$sections" = "$template_sections" ] \
        && grep -q '^- \[ \] Extended check' "$template"
}

# The old checklist name is gone from every tracked file. The string is split so that this file does not
# find itself.
old_name='release-''abnahme'
# git grep exits 1 when nothing matches; any other non-zero code is a git error and must not pass.
no_old_name() {
    local status=0
    git -C "$root" grep -q -F -- "$old_name" -- . ':!tasks' || status=$?
    [ "$status" -eq 1 ]
}

check "dev-docs/smoke-test.md exists" test -f "$smoke"
check "no tracked file mentions the old checklist name" no_old_name
check "every smoke test step has an expected result" no_steps_without_result
check "smoke test steps are numbered without gaps" steps_are_consecutive
check "standard run is at most 20 minutes and the core sections at most 11" budget_within
check "the extended check is a section of its own" grep -q '^## Erweiterte Prüfung$' "$smoke"
check "releasing.md links the smoke test" grep -q 'smoke-test.md' "$releasing"
check "smoke-test.md holds no absolute home path" test -z "$(grep -F '/Users/' "$smoke")"

check "release issue template exists" test -f "$template"
check "release issue template lists every smoke test section" template_matches_sections
check "CONTRIBUTING.md links the release checklist" grep -q 'dev-docs/releasing.md' "$contributing"
check "releasing.md describes the release notes step" grep -q '^## Neuerungen schreiben (ReleaseNotes.md)$' "$releasing"
check "releasing.md names the release notes check" grep -q 'check-release-notes.sh' "$releasing"
check "the release issue template asks for the approved release notes in both languages" grep -q 'ReleaseNotes.md and ReleaseNotes.en.md have the approved section' "$template"
check "releasing.md names both release notes files" grep -q 'ReleaseNotes.en.md' "$releasing"
check "releasing.md has the checklist section" grep -q '^## Release-Checkliste$' "$releasing"
check "releasing.md records the approval decision" grep -q '^## Freigabe-Hürde in release.yml' "$releasing"
check "releasing.md names the issue template" grep -q 'ISSUE_TEMPLATE/release.md' "$releasing"
check "the checklist updates the Homebrew tap after publishing" grep -q '^8\. Nach dem Veröffentlichen sofort den Homebrew-Tap aktualisieren' "$releasing"
check "the release issue template has the Homebrew tap step" grep -q '^- \[ \] Homebrew tap updated' "$template"

check "public-interface.md exists" test -f "$interface"
for heading in '## 1. Profilformat' '## 2. Einstellungen und Bindungen' '## 3. Standardbelegung' '## 4. Linux-Socket-Vertrag' '## 5. Release-Dateien und Update-Format' '## 6. Änderungsregeln'; do
    check "public-interface.md has the heading '$heading'" grep -q -F -x -- "$heading" "$interface"
done
check "releasing.md links public-interface.md" grep -q 'public-interface.md' "$releasing"
check "releasing.md keeps the rules up to 0.7.0 as history" grep -q -F -x '### Verlauf: Regeln bis 0.7.0' "$releasing"
check "the release issue template asks for the interface review" grep -q 'CompatibilityFixtures' "$template"

finish
