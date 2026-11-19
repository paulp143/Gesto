#!/bin/bash
# Prints the app version and build number for a release tag vX.Y.Z (issue #128).
# Output is in GitHub step-output format: marketing_version=X.Y.Z and build_number=N.
set -euo pipefail

[ $# -eq 1 ] || { echo "usage: version.sh vX.Y.Z" >&2; exit 2; }
tag=$1

re='^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
[[ "$tag" =~ $re ]] || { echo "error: tag '$tag' is not vX.Y.Z" >&2; exit 2; }

git rev-parse --git-dir >/dev/null 2>&1 || {
    echo "error: not inside a git repository" >&2
    exit 3
}
[ "$(git rev-parse --is-shallow-repository)" = false ] || {
    echo "error: shallow clone; the build number needs the full history" >&2
    exit 3
}

tag_commit=$(git rev-parse -q --verify "refs/tags/$tag^{commit}") || {
    echo "error: tag $tag not found" >&2
    exit 1
}
[ "$tag_commit" = "$(git rev-parse HEAD)" ] || {
    echo "error: HEAD is not $tag" >&2
    exit 1
}

echo "marketing_version=${tag#v}"
echo "build_number=$(git rev-list --count HEAD)"
