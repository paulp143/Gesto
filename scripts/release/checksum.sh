#!/bin/bash
# Writes <file>.sha256 next to a file in `shasum -a 256` format and prints it (issues #130, #173).
# Usage: checksum.sh <file>
set -euo pipefail

[ $# -eq 1 ] || { echo "usage: checksum.sh <file>" >&2; exit 2; }
[ -f "$1" ] || { echo "error: $1 not found" >&2; exit 2; }

dir=$(cd -- "$(dirname -- "$1")" && pwd)
name=$(basename -- "$1")
if command -v shasum >/dev/null 2>&1; then
    (cd -- "$dir" && shasum -a 256 -- "$name" > "$name.sha256" && cat -- "$name.sha256")
elif command -v sha256sum >/dev/null 2>&1; then
    (cd -- "$dir" && sha256sum -- "$name" > "$name.sha256" && cat -- "$name.sha256")
else
    echo "error: neither shasum nor sha256sum is available" >&2
    exit 1
fi
