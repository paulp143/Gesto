#!/bin/bash
# Verifies the signature of the release app and its designated requirement (issues #129, #130).
# Usage: verify-signature.sh --certificate-sha1-file FILE [--identifier ID] <App.app>
# The designated requirement must name the bundle identifier and the pinned certificate hash and must
# not be a cdhash (an ad-hoc signature would lose the Accessibility permission on every update).
set -euo pipefail

usage() {
    echo "usage: verify-signature.sh --certificate-sha1-file FILE [--identifier ID] <App.app>" >&2
    exit 2
}

sha1_file=""
identifier="com.gesto.app"
app=""
while [ $# -gt 0 ]; do
    case "$1" in
        --certificate-sha1-file) [ $# -ge 2 ] || usage; sha1_file=$2; shift 2 ;;
        --identifier) [ $# -ge 2 ] || usage; identifier=$2; shift 2 ;;
        -*) usage ;;
        *) [ -z "$app" ] || usage; app=$1; shift ;;
    esac
done
if [ -z "$sha1_file" ] || [ -z "$app" ]; then usage; fi

[ -f "$sha1_file" ] || { echo "error: $sha1_file is missing; see docs/signing.md" >&2; exit 3; }
pinned=$(tr -d '[:space:]' < "$sha1_file" | tr '[:upper:]' '[:lower:]')
[[ "$pinned" =~ ^[0-9a-f]{40}$ ]] || {
    echo "error: $sha1_file does not contain a SHA-1 hash; see docs/signing.md" >&2
    exit 3
}
[ -d "$app" ] || { echo "error: $app not found" >&2; exit 2; }

codesign --verify --deep --strict --verbose=2 "$app" || {
    echo "error: the signature of $app does not verify" >&2
    exit 1
}

info=$(codesign -d --verbose=4 "$app" 2>&1)
[[ "$info" == *"Identifier=$identifier"* ]] || {
    echo "error: Identifier is not $identifier" >&2
    exit 1
}
flags_re='flags=0x[0-9a-f]+\([^)]*runtime'
[[ "$info" =~ $flags_re ]] || {
    echo "error: the hardened runtime flag is missing" >&2
    exit 1
}

# codesign prefixes a computed (implicit) requirement with "# ", e.g. "# designated => cdhash ...".
dr=$(codesign -d -r- "$app" 2>/dev/null | sed -n 's/^[# ]*designated => //p' || true)
dr_lower=$(printf '%s' "$dr" | tr '[:upper:]' '[:lower:]')
case "$dr" in
    *cdhash*)
        echo "error: the designated requirement is a cdhash (ad-hoc signature): $dr" >&2
        exit 1
        ;;
esac
case "$dr" in
    *"identifier \"$identifier\""*) ;;
    *) echo "error: the designated requirement does not name $identifier: $dr" >&2; exit 1 ;;
esac
case "$dr_lower" in
    *"h\"$pinned\""*) ;;
    *) echo "error: the designated requirement does not contain the pinned certificate: $dr" >&2; exit 1 ;;
esac

echo "designated => $dr"
