#!/bin/bash
# Writes <file>.sha256 next to a file in `shasum -a 256` format and prints it (issue #130).
# Usage: checksum.sh <file>
set -euo pipefail

[ $# -eq 1 ] || { echo "usage: checksum.sh <file>" >&2; exit 2; }
[ -f "$1" ] || { echo "error: $1 not found" >&2; exit 2; }

dir=$(cd "$(dirname "$1")" && pwd)
name=$(basename "$1")
(cd "$dir" && shasum -a 256 "$name" > "$name.sha256" && cat "$name.sha256")
