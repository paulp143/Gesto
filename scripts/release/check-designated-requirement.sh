#!/bin/bash
# Compares the designated requirement of two builds (issue #129).
# Usage: check-designated-requirement.sh <A.app> <B.app>
# Same requirement means the Accessibility permission survives an update from A to B.
set -euo pipefail

[ $# -eq 2 ] || { echo "usage: check-designated-requirement.sh <A.app> <B.app>" >&2; exit 2; }
a=$1
b=$2
for path in "$a" "$b"; do
    [ -e "$path" ] || { echo "error: $path not found" >&2; exit 2; }
done

designated() {
    # codesign prefixes a computed (implicit) requirement with "# ", e.g. "# designated => cdhash ...".
    codesign -d -r- "$1" 2>/dev/null | sed -n 's/^[# ]*designated => //p' || true
}

dr_a=$(designated "$a")
dr_b=$(designated "$b")
[ -n "$dr_a" ] || { echo "error: $a is not signed" >&2; exit 1; }
[ -n "$dr_b" ] || { echo "error: $b is not signed" >&2; exit 1; }

echo "A: designated => $dr_a"
echo "B: designated => $dr_b"

case "$dr_a$dr_b" in
    *cdhash*)
        echo "error: ad-hoc signature; the permission would not survive updates" >&2
        exit 1
        ;;
esac
[ "$dr_a" = "$dr_b" ] || { echo "error: designated requirements differ" >&2; exit 1; }
echo "ok: designated requirements match"
