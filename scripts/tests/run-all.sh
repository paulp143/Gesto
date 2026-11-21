#!/bin/bash
# Runs every scripts/tests/test-*.sh and fails if one fails (issues #128–#130).
set -euo pipefail
cd "$(dirname "$0")"
status=0
for test in test-*.sh; do
    echo "== $test"
    bash "$test" || status=1
done
exit "$status"
