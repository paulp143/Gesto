#!/bin/bash
# Packages the signed Gesto.app as Gesto-<version>.zip for the in-app update (issue #191).
# Usage: make-zip.sh --app PATH --version X.Y.Z [--output DIR]
# Prints the path of the archive. Default output: the folder that contains the app.
set -euo pipefail

usage() {
    echo "usage: make-zip.sh --app PATH --version X.Y.Z [--output DIR]" >&2
    exit 2
}

app=""
version=""
output=""
while [ $# -gt 0 ]; do
    case "$1" in
        --app) [ $# -ge 2 ] || usage; app=$2; shift 2 ;;
        --version) [ $# -ge 2 ] || usage; version=$2; shift 2 ;;
        --output) [ $# -ge 2 ] || usage; output=$2; shift 2 ;;
        *) usage ;;
    esac
done
if [ -z "$app" ] || [ -z "$version" ]; then usage; fi

version_re='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$version" =~ $version_re ]] || { echo "error: version '$version' is not X.Y.Z" >&2; exit 2; }
[ -d "$app" ] || { echo "error: $app not found" >&2; exit 2; }
[ "$(basename "$app")" = "Gesto.app" ] || { echo "error: the app must be named Gesto.app" >&2; exit 2; }

output=${output:-$(dirname "$app")}
mkdir -p "$output"
zip="$output/Gesto-$version.zip"
rm -f "$zip"
# --keepParent keeps "Gesto.app/" as the top level folder of the archive.
/usr/bin/ditto -c -k --keepParent "$app" "$zip"
echo "$zip"
