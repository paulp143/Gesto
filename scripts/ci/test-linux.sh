#!/bin/bash
# Builds and tests GestoCore and GestoLinux inside a Linux container (issue #166).
# Usage: scripts/ci/test-linux.sh [core|linux|all]   (default: all)
# Memory and CPU are capped because the development Mac has 16 GB RAM.
set -euo pipefail

target="${1:-all}"
case "$target" in
    core) packages="GestoCore" ;;
    linux) packages="GestoLinux" ;;
    all) packages="GestoCore GestoLinux" ;;
    *) echo "usage: $0 [core|linux|all]" >&2; exit 64 ;;
esac

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
image="${GESTO_LINUX_IMAGE:-swift:6.0}"
# The name goes to `docker run`; reject anything that could be read as an option.
if [[ ! "$image" =~ ^[A-Za-z0-9][A-Za-z0-9._/:@-]*$ ]]; then
    echo "invalid image name: $image" >&2
    exit 64
fi

docker run --rm --memory 4g --memory-swap 4g --cpus 2 \
    -v "$repo_root":/src:ro -v gesto-linux-build:/build -w /src \
    -e PACKAGES="$packages" "$image" bash -c '
        set -euo pipefail
        for package in $PACKAGES; do
            scratch="/build/$package"
            echo "== $package: build"
            swift build --package-path "$package" --scratch-path "$scratch" -j 2 -Xswiftc -warnings-as-errors
            echo "== $package: test"
            swift test --package-path "$package" --scratch-path "$scratch" -j 2 -Xswiftc -warnings-as-errors
        done
    '
